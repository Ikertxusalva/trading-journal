#if canImport(EventKit)
import EventKit
import Foundation

/// Lectura y escritura en el Calendario y Recordatorios del iPhone (EventKit).
/// La decisión de qué sincronizar está en `DeviceSync`; aquí solo se traduce.
@MainActor
final class DeviceCalendarService {
    static let shared = DeviceCalendarService()
    let store = EKEventStore()

    /// Eventos que se sincronizan: desde hace 2 meses hasta dentro de un año.
    static func eventWindow(now: Date = Date()) -> (start: Date, end: Date) {
        (Calendar.app.startOfDay(for: now).adding(days: -60), Calendar.app.startOfDay(for: now).adding(days: 366))
    }

    // MARK: Permisos

    enum Access { case granted, denied, notAsked }

    func access(_ type: EKEntityType) -> Access {
        switch EKEventStore.authorizationStatus(for: type) {
        case .fullAccess: return .granted
        case .notDetermined: return .notAsked
        default: return .denied
        }
    }

    func requestAccess(_ type: EKEntityType) async -> Bool {
        do {
            switch type {
            case .event: return try await store.requestFullAccessToEvents()
            case .reminder: return try await store.requestFullAccessToReminders()
            @unknown default: return false
            }
        } catch {
            return false
        }
    }

    // MARK: Eventos

    private func isSynced(_ calendar: EKCalendar) -> Bool {
        calendar.type != .birthday
    }

    /// Identificador local: el de EventKit y, si se repite, la fecha de esa repetición.
    static func eventID(_ e: EKEvent) -> String {
        guard e.hasRecurrenceRules, let date = e.occurrenceDate else { return e.calendarItemIdentifier }
        return e.calendarItemIdentifier + "@" + String(Int(date.timeIntervalSince1970))
    }

    static func eventKey(_ e: EKEvent) -> String {
        let base = e.calendarItemExternalIdentifier ?? e.calendarItemIdentifier
        guard e.hasRecurrenceRules, let date = e.occurrenceDate else { return base }
        return base + "@" + String(Int(date.timeIntervalSince1970))
    }

    static func fields(_ e: EKEvent) -> DeviceSync.EventFields {
        let alert = e.alarms?.first(where: { $0.absoluteDate == nil }).map { Int((-$0.relativeOffset / 60).rounded()) }
        return DeviceSync.EventFields(title: e.title ?? "", notes: e.notes ?? "", allDay: e.isAllDay,
                                      start: e.startDate, end: e.endDate ?? e.startDate, alertMinutes: alert)
    }

    func fetchEvents() -> [String: EKEvent] {
        let w = Self.eventWindow()
        let calendars = store.calendars(for: .event).filter(isSynced)
        guard !calendars.isEmpty else { return [:] }
        let predicate = store.predicateForEvents(withStart: w.start, end: w.end, calendars: calendars)
        var result: [String: EKEvent] = [:]
        for e in store.events(matching: predicate) { result[Self.eventID(e)] = e }
        return result
    }

    /// ¿Sigue existiendo en el iPhone un evento que no se ha leído?
    func eventExists(_ id: String) -> Bool {
        let parts = id.split(separator: "@", maxSplits: 1).map(String.init)
        guard store.calendarItem(withIdentifier: parts[0]) != nil else { return false }
        if parts.count == 2, let t = Double(parts[1]) {
            // Una repetición dentro del periodo leído que no aparece es que se borró.
            let w = Self.eventWindow()
            let date = Date(timeIntervalSince1970: t)
            return date < w.start || date >= w.end
        }
        return true
    }

    func write(_ f: DeviceSync.EventFields, to e: EKEvent) {
        e.title = f.title
        e.notes = f.notes.isEmpty ? nil : f.notes
        e.isAllDay = f.allDay
        if f.allDay {
            e.startDate = Calendar.app.startOfDay(for: f.start)
            e.endDate = f.lastDay.adding(days: 1).addingTimeInterval(-1)
        } else {
            e.startDate = f.start
            e.endDate = max(f.end, f.start)
        }
        e.alarms?.filter { $0.absoluteDate == nil }.forEach { e.removeAlarm($0) }
        if let minutes = f.alertMinutes { e.addAlarm(EKAlarm(relativeOffset: TimeInterval(-minutes * 60))) }
    }

    func newEvent() -> EKEvent? {
        guard let calendar = store.defaultCalendarForNewEvents, calendar.allowsContentModifications else { return nil }
        let e = EKEvent(eventStore: store)
        e.calendar = calendar
        return e
    }

    func save(_ e: EKEvent) -> Bool {
        (try? store.save(e, span: .thisEvent, commit: true)) != nil
    }

    func remove(_ e: EKEvent) {
        try? store.remove(e, span: .thisEvent, commit: true)
    }

    // MARK: Recordatorios

    func fetchReminders() async -> [String: EKReminder] {
        let calendars = store.calendars(for: .reminder)
        guard !calendars.isEmpty else { return [:] }
        let open = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: calendars)
        let done = store.predicateForCompletedReminders(withCompletionDateStarting: Date().adding(days: -60),
                                                        ending: Date().adding(days: 1), calendars: calendars)
        var result: [String: EKReminder] = [:]
        for predicate in [open, done] {
            for r in await fetch(predicate) { result[r.calendarItemIdentifier] = r }
        }
        return result
    }

    private func fetch(_ predicate: NSPredicate) async -> [EKReminder] {
        await withCheckedContinuation { cont in
            store.fetchReminders(matching: predicate) { reminders in
                cont.resume(returning: reminders ?? [])
            }
        }
    }

    func reminderExists(_ id: String) -> Bool {
        store.calendarItem(withIdentifier: id) != nil
    }

    static func reminderKey(_ r: EKReminder) -> String {
        r.calendarItemExternalIdentifier ?? r.calendarItemIdentifier
    }

    static func fields(_ r: EKReminder) -> DeviceSync.ReminderFields {
        var due: DeviceSync.Due?
        if let c = r.dueDateComponents, let date = Calendar.app.date(from: c) {
            due = c.hour != nil ? .time(date) : .day(Calendar.app.startOfDay(for: date))
        }
        return DeviceSync.ReminderFields(title: r.title ?? "", notes: r.notes ?? "", done: r.isCompleted,
                                         priority: (1...4).contains(r.priority), due: due)
    }

    func write(_ f: DeviceSync.ReminderFields, to r: EKReminder) {
        r.title = f.title
        r.notes = f.notes.isEmpty ? nil : f.notes
        r.isCompleted = f.done
        if f.priority != (1...4).contains(r.priority) { r.priority = f.priority ? 1 : 0 }
        r.alarms?.forEach { r.removeAlarm($0) }
        switch f.due {
        case nil:
            r.dueDateComponents = nil
        case let .day(date):
            r.dueDateComponents = Calendar.app.dateComponents([.year, .month, .day], from: date)
        case let .time(date):
            r.dueDateComponents = Calendar.app.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            r.addAlarm(EKAlarm(absoluteDate: date))
        }
    }

    func newReminder() -> EKReminder? {
        guard let calendar = store.defaultCalendarForNewReminders(), calendar.allowsContentModifications else { return nil }
        let r = EKReminder(eventStore: store)
        r.calendar = calendar
        return r
    }

    func save(_ r: EKReminder) -> Bool {
        (try? store.save(r, commit: true)) != nil
    }

    func remove(_ r: EKReminder) {
        try? store.remove(r, commit: true)
    }
}
#endif
