import Foundation

// MARK: - Calendario y Recordatorios del iPhone
//
// Sincronización en los dos sentidos (ver `DeviceSync`). Los enlaces app ↔ iPhone
// son propios de cada dispositivo y se guardan en UserDefaults, fuera de tus datos.

struct DeviceSyncState: Equatable {
    var running = false
    var lastSync: Date?
    var events = 0
    var reminders = 0
    var message: String?
}

extension AppStore {
    enum DeviceSyncKey {
        static let events = "deviceSync.events"
        static let reminders = "deviceSync.reminders"
        static let eventLinks = "deviceSync.eventLinks"
        static let reminderLinks = "deviceSync.reminderLinks"
        static let lastSync = "deviceSync.lastSync"
    }

    private var defaults: UserDefaults { .standard }

    var syncDeviceEvents: Bool {
        get { defaults.bool(forKey: DeviceSyncKey.events) }
        set { defaults.set(newValue, forKey: DeviceSyncKey.events); objectWillChange.send() }
    }

    var syncDeviceReminders: Bool {
        get { defaults.bool(forKey: DeviceSyncKey.reminders) }
        set { defaults.set(newValue, forKey: DeviceSyncKey.reminders); objectWillChange.send() }
    }

    var lastDeviceSync: Date? {
        deviceSyncState.lastSync ?? (defaults.object(forKey: DeviceSyncKey.lastSync) as? Double).map { Date(timeIntervalSince1970: $0) }
    }

    func deviceLinks(_ key: String) -> [UUID: DeviceSync.Link] {
        guard let raw = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: DeviceSync.Link].self, from: raw) else { return [:] }
        var result: [UUID: DeviceSync.Link] = [:]
        for (k, v) in decoded { if let id = UUID(uuidString: k) { result[id] = v } }
        return result
    }

    func setDeviceLinks(_ links: [UUID: DeviceSync.Link], _ key: String) {
        let raw = Dictionary(uniqueKeysWithValues: links.map { ($0.key.uuidString, $0.value) })
        defaults.set(try? JSONEncoder().encode(raw), forKey: key)
    }

    /// Olvida los enlaces (no borra nada en el iPhone ni en la app).
    func forgetDeviceLinks() {
        defaults.removeObject(forKey: DeviceSyncKey.eventLinks)
        defaults.removeObject(forKey: DeviceSyncKey.reminderLinks)
    }

    /// Un recordatorio de «Hoy» sin fecha se fecha hoy, para que en el iPhone también salga hoy.
    func prepareRemindersForDeviceSync(now: Date = Date()) {
        applyDevice(automatic: true) { data in
            for i in data.reminders.indices
            where data.reminders[i].bucket == .today && data.reminders[i].dueDate == nil && !data.reminders[i].isDone {
                data.reminders[i].dueDate = Calendar.app.startOfDay(for: now)
            }
        }
    }

    /// Elementos de la app tal y como los ve la sincronización.
    func deviceSyncAppEvents(now: Date = Date()) -> [DeviceSync.AppItem] {
        let windowStart = Calendar.app.startOfDay(for: now).adding(days: -60)
        return data.events.map {
            DeviceSync.AppItem(id: $0.id, key: $0.externalKey, fp: DeviceSync.EventFields($0).fp,
                               exportable: $0.end >= windowStart)
        }
    }

    func deviceSyncAppReminders(now: Date = Date()) -> [DeviceSync.AppItem] {
        data.reminders.map {
            DeviceSync.AppItem(id: $0.id, key: $0.externalKey, fp: DeviceSync.ReminderFields($0, today: now).fp,
                               exportable: !$0.isDone)
        }
    }

    /// Llamado cuando cambian eventos o recordatorios en la app.
    func noteLocalChangeForDevice() {
        guard !applyingDevice else { return }
        scheduleDeviceSync(after: 2)
    }

    func scheduleDeviceSync(after seconds: Double = 1) {
        guard storage == .documents, syncDeviceEvents || syncDeviceReminders else { return }
        deviceSyncTask?.cancel()
        deviceSyncTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await self?.syncDeviceNow()
        }
    }

    /// Activa o desactiva una parte, pidiendo permiso si hace falta. Devuelve un error para mostrar.
    func setDeviceSync(events: Bool? = nil, reminders: Bool? = nil) async -> String? {
        #if canImport(EventKit) && os(iOS)
        let service = DeviceCalendarService.shared
        if events == true, !(await service.requestAccess(.event)) {
            return "Life OS no tiene permiso para tu Calendario. Actívalo en Ajustes del iPhone › Privacidad › Calendarios."
        }
        if reminders == true, !(await service.requestAccess(.reminder)) {
            return "Life OS no tiene permiso para tus Recordatorios. Actívalo en Ajustes del iPhone › Privacidad › Recordatorios."
        }
        if let events { syncDeviceEvents = events }
        if let reminders { syncDeviceReminders = reminders }
        if events == true || reminders == true { await syncDeviceNow() }
        return nil
        #else
        return "Solo disponible en el iPhone."
        #endif
    }

    func syncDeviceNow() async {
        #if canImport(EventKit) && os(iOS)
        guard storage == .documents, !deviceSyncState.running else { return }
        let service = DeviceCalendarService.shared
        let doEvents = syncDeviceEvents && service.access(.event) == .granted
        let doReminders = syncDeviceReminders && service.access(.reminder) == .granted
        guard doEvents || doReminders else { return }
        deviceSyncState.running = true
        defer { deviceSyncState.running = false }

        var skipped = 0
        if doEvents { skipped += syncDeviceEvents(service) }
        if doReminders { skipped += await syncDeviceReminders(service) }

        let now = Date()
        defaults.set(now.timeIntervalSince1970, forKey: DeviceSyncKey.lastSync)
        deviceSyncState.lastSync = now
        deviceSyncState.events = doEvents ? deviceLinks(DeviceSyncKey.eventLinks).count : 0
        deviceSyncState.reminders = doReminders ? deviceLinks(DeviceSyncKey.reminderLinks).count : 0
        deviceSyncState.message = skipped > 0
            ? "No se borraron \(skipped) elementos del iPhone: eran demasiados de golpe. Se han vuelto a traer a la app."
            : nil
        #endif
    }

    #if canImport(EventKit) && os(iOS)
    private func syncDeviceEvents(_ service: DeviceCalendarService) -> Int {
        let ek = service.fetchEvents()
        let ext = ek.map { id, e in
            DeviceSync.ExtItem(id: id, key: DeviceCalendarService.eventKey(e),
                               fp: DeviceCalendarService.fields(e).fp,
                               readOnly: !(e.calendar?.allowsContentModifications ?? false))
        }
        var links = deviceLinks(DeviceSyncKey.eventLinks)
        let plan = DeviceSync.plan(app: deviceSyncAppEvents(), ext: ext, links: links,
                                   extExists: service.eventExists)
        links = plan.links
        var events = data.events
        func index(_ id: UUID) -> Int? { events.firstIndex { $0.id == id } }

        for step in plan.steps {
            switch step {
            case let .pull(appID, extID):
                guard let i = index(appID), let e = ek[extID] else { continue }
                DeviceCalendarService.fields(e).apply(to: &events[i])
                events[i].externalKey = DeviceCalendarService.eventKey(e)
            case let .push(appID, extID):
                guard let i = index(appID), let e = ek[extID] else { continue }
                service.write(DeviceSync.EventFields(events[i]), to: e)
                if service.save(e) { links[appID] = .init(ext: extID, fp: DeviceCalendarService.fields(e).fp) }
            case let .importNew(extID):
                guard let e = ek[extID] else { continue }
                var item = CalendarEvent(title: "", start: e.startDate, end: e.endDate ?? e.startDate)
                DeviceCalendarService.fields(e).apply(to: &item)
                item.colorIndex = 4
                item.externalKey = DeviceCalendarService.eventKey(e)
                events.append(item)
                links[item.id] = .init(ext: extID, fp: DeviceCalendarService.fields(e).fp)
            case let .exportNew(appID):
                guard let i = index(appID), let e = service.newEvent() else { continue }
                service.write(DeviceSync.EventFields(events[i]), to: e)
                guard service.save(e) else { continue }
                events[i].externalKey = DeviceCalendarService.eventKey(e)
                links[appID] = .init(ext: DeviceCalendarService.eventID(e), fp: DeviceCalendarService.fields(e).fp)
            case let .deleteApp(appID):
                events.removeAll { $0.id == appID }
                links[appID] = nil
            case let .deleteExt(extID):
                if let e = ek[extID] { service.remove(e) }
            }
        }
        applyDevice { $0.events = events }
        for case let .exportNew(id) in plan.steps { NotificationService.cancel(id: id) }
        setDeviceLinks(links, DeviceSyncKey.eventLinks)
        return plan.skippedDeletes
    }

    private func syncDeviceReminders(_ service: DeviceCalendarService) async -> Int {
        prepareRemindersForDeviceSync()
        let ek = await service.fetchReminders()
        let ext = ek.map { id, r in
            DeviceSync.ExtItem(id: id, key: DeviceCalendarService.reminderKey(r),
                               fp: DeviceCalendarService.fields(r).fp,
                               readOnly: !(r.calendar?.allowsContentModifications ?? false))
        }
        var links = deviceLinks(DeviceSyncKey.reminderLinks)
        let plan = DeviceSync.plan(app: deviceSyncAppReminders(), ext: ext, links: links,
                                   extExists: service.reminderExists)
        links = plan.links
        var reminders = data.reminders
        func index(_ id: UUID) -> Int? { reminders.firstIndex { $0.id == id } }

        for step in plan.steps {
            switch step {
            case let .pull(appID, extID):
                guard let i = index(appID), let r = ek[extID] else { continue }
                DeviceCalendarService.fields(r).apply(to: &reminders[i])
                reminders[i].externalKey = DeviceCalendarService.reminderKey(r)
            case let .push(appID, extID):
                guard let i = index(appID), let r = ek[extID] else { continue }
                service.write(DeviceSync.ReminderFields(reminders[i]), to: r)
                if service.save(r) { links[appID] = .init(ext: extID, fp: DeviceCalendarService.fields(r).fp) }
            case let .importNew(extID):
                guard let r = ek[extID] else { continue }
                var item = ReminderItem(title: "")
                DeviceCalendarService.fields(r).apply(to: &item)
                if item.isDone { item.completedAt = r.completionDate ?? Date() }
                item.createdAt = r.creationDate ?? Date()
                item.externalKey = DeviceCalendarService.reminderKey(r)
                reminders.insert(item, at: 0)
                links[item.id] = .init(ext: extID, fp: DeviceCalendarService.fields(r).fp)
            case let .exportNew(appID):
                guard let i = index(appID), let r = service.newReminder() else { continue }
                service.write(DeviceSync.ReminderFields(reminders[i]), to: r)
                guard service.save(r) else { continue }
                reminders[i].externalKey = DeviceCalendarService.reminderKey(r)
                links[appID] = .init(ext: r.calendarItemIdentifier, fp: DeviceCalendarService.fields(r).fp)
            case let .deleteApp(appID):
                reminders.removeAll { $0.id == appID }
                links[appID] = nil
            case let .deleteExt(extID):
                if let r = ek[extID] { service.remove(r) }
            }
        }
        applyDevice { $0.reminders = reminders }
        for case let .exportNew(id) in plan.steps { NotificationService.cancel(id: id) }
        setDeviceLinks(links, DeviceSyncKey.reminderLinks)
        return plan.skippedDeletes
    }
    #endif

    /// Aplica cambios traídos del iPhone sin que cuenten como cambios locales para el iPhone.
    ///
    /// Para la sincronización con tu cuenta, lo que traes del Calendario o de Recordatorios
    /// es tuyo (cuenta como cambio). Lo que solo apunta la app para enlazar cada elemento
    /// (`externalKey`) o prepara antes de sincronizar (`automatic`) no cuenta.
    func applyDevice(automatic: Bool = false, _ change: (inout AppData) -> Void) {
        var copy = data
        change(&copy)
        guard copy.events != data.events || copy.reminders != data.reminders else { return }
        let onlyLinks = Self.withoutDeviceLinks(copy) == Self.withoutDeviceLinks(data)
        applyingDevice = true
        if automatic || onlyLinks {
            automaticChange { data = copy }
        } else {
            data = copy
        }
        applyingDevice = false
    }

    /// Eventos y recordatorios sin las marcas de enlace con el iPhone.
    static func withoutDeviceLinks(_ d: AppData) -> AppData {
        var d = d
        for i in d.events.indices { d.events[i].externalKey = nil }
        for i in d.reminders.indices { d.reminders[i].externalKey = nil }
        return d
    }
}
