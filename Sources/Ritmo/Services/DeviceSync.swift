import Foundation

/// Sincronización en los dos sentidos entre la app y el Calendario / Recordatorios del iPhone.
///
/// La lógica es independiente de EventKit para poder probarla:
/// - Cada elemento se reduce a una «huella» (`fp`) con los campos que se sincronizan.
/// - Cada iPhone guarda sus propios enlaces app ↔ iPhone con la huella de la última sincronización.
/// - Si solo cambió un lado, ese lado gana; si cambiaron los dos, gana el iPhone.
enum DeviceSync {
    struct Link: Codable, Hashable {
        var ext: String
        var fp: String
    }

    struct AppItem: Hashable {
        var id: UUID
        /// Identificador del elemento en el calendario (compartido entre dispositivos).
        var key: String?
        var fp: String
        /// Si no está enlazado, ¿se crea en el iPhone? (p. ej. no se suben recordatorios ya hechos).
        var exportable: Bool
    }

    struct ExtItem: Hashable {
        /// Identificador local de EventKit (con la fecha de la repetición si es recurrente).
        var id: String
        /// Identificador compartido entre dispositivos.
        var key: String
        var fp: String
        /// Calendarios de solo lectura (suscripciones…): no se escribe en ellos.
        var readOnly = false
    }

    enum Step: Hashable {
        /// Copia el iPhone en la app.
        case pull(app: UUID, ext: String)
        /// Copia la app en el iPhone.
        case push(app: UUID, ext: String)
        /// Crea en la app un elemento nuevo del iPhone.
        case importNew(ext: String)
        /// Crea en el iPhone un elemento nuevo de la app.
        case exportNew(app: UUID)
        case deleteApp(UUID)
        case deleteExt(String)
    }

    struct Plan {
        var steps: [Step] = []
        /// Enlaces tras aplicar el plan (los de `importNew`/`exportNew` se añaden al aplicarlo).
        var links: [UUID: Link] = [:]
        /// Borrados en el iPhone que no se hicieron por ser demasiados de golpe.
        var skippedDeletes = 0

        var changesApp: Bool {
            steps.contains {
                switch $0 { case .pull, .importNew, .deleteApp: true; default: false }
            }
        }
    }

    /// Más borrados que esto de golpe en el iPhone se consideran un error (datos borrados,
    /// copia restaurada…) y no se ejecutan: solo se sueltan los enlaces.
    static func maxSafeDeletes(links: Int) -> Int { max(3, links / 4) }

    static func plan(app: [AppItem], ext: [ExtItem], links: [UUID: Link],
                     extExists: (String) -> Bool) -> Plan {
        let appByID = Dictionary(app.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let extByID = Dictionary(ext.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var plan = Plan()
        var linkedExt = Set<String>()
        var deletes: [(UUID, String)] = []

        for (appID, link) in links.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            let a = appByID[appID], e = extByID[link.ext]
            switch (a, e) {
            case let (a?, e?):
                linkedExt.insert(e.id)
                if a.fp == e.fp {
                    plan.links[appID] = Link(ext: e.id, fp: e.fp)
                } else if a.fp == link.fp || e.readOnly {
                    plan.steps.append(.pull(app: appID, ext: e.id))
                    plan.links[appID] = Link(ext: e.id, fp: e.fp)
                } else if e.fp == link.fp {
                    plan.steps.append(.push(app: appID, ext: e.id))
                    plan.links[appID] = Link(ext: e.id, fp: a.fp)
                } else {
                    // Cambió en los dos sitios: gana el iPhone.
                    plan.steps.append(.pull(app: appID, ext: e.id))
                    plan.links[appID] = Link(ext: e.id, fp: e.fp)
                }
            case (nil, let e?):
                // Borrado en la app.
                linkedExt.insert(e.id)
                if !e.readOnly { deletes.append((appID, e.id)) }
            case (_?, nil):
                if extExists(link.ext) {
                    // Sigue en el iPhone, pero fuera de lo que se ha leído: se deja como está.
                    plan.links[appID] = link
                    linkedExt.insert(link.ext)
                } else {
                    plan.steps.append(.deleteApp(appID))
                }
            case (nil, nil):
                break
            }
        }

        if deletes.count > maxSafeDeletes(links: links.count) {
            plan.skippedDeletes = deletes.count
            // Los elementos siguen en el iPhone: al no tener enlace se volverán a traer a la app.
        } else {
            plan.steps += deletes.map { .deleteExt($0.1) }
            deletes.forEach { linkedExt.insert($0.1) }
        }

        // Elementos del iPhone sin enlace: se adopta el de la app con la misma clave o se crea.
        let linkedApp = Set(links.keys)
        var appByKey: [String: AppItem] = [:]
        for a in app where !linkedApp.contains(a.id) {
            if let key = a.key, appByKey[key] == nil { appByKey[key] = a }
        }
        var adopted = Set<UUID>()
        for e in ext where !linkedExt.contains(e.id) {
            if let a = appByKey[e.key], !adopted.contains(a.id) {
                adopted.insert(a.id)
                if a.fp != e.fp { plan.steps.append(.pull(app: a.id, ext: e.id)) }
                plan.links[a.id] = Link(ext: e.id, fp: e.fp)
            } else {
                plan.steps.append(.importNew(ext: e.id))
            }
        }

        // Elementos nuevos de la app (sin enlace ni clave): se crean en el iPhone.
        for a in app where !linkedApp.contains(a.id) && !adopted.contains(a.id) && a.key == nil && a.exportable {
            plan.steps.append(.exportNew(app: a.id))
        }
        return plan
    }
}

// MARK: - Campos que se sincronizan

extension DeviceSync {
    private static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let minuteFormat: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return f
    }()

    static func clean(_ s: String?) -> String {
        (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "|", with: "/")
    }

    struct EventFields: Equatable {
        var title: String
        var notes: String
        var allDay: Bool
        var start: Date
        var end: Date
        var alertMinutes: Int?

        /// Último día de un evento de día completo (vale tanto «hasta las 23:59» como «hasta las 0:00 del día siguiente»).
        var lastDay: Date {
            Calendar.app.startOfDay(for: max(start, end.addingTimeInterval(-1)))
        }

        var fp: String {
            let alert = alertMinutes.map(String.init) ?? "-"
            if allDay {
                return ["D", clean(title), clean(notes), dayFormat.string(from: start), dayFormat.string(from: lastDay), alert].joined(separator: "|")
            }
            return ["T", clean(title), clean(notes), minuteFormat.string(from: start), minuteFormat.string(from: end), alert].joined(separator: "|")
        }

        init(title: String, notes: String, allDay: Bool, start: Date, end: Date, alertMinutes: Int?) {
            self.title = title
            self.notes = notes
            self.allDay = allDay
            self.start = start
            self.end = end
            self.alertMinutes = alertMinutes
        }

        init(_ e: CalendarEvent) {
            self.init(title: e.title, notes: e.notes, allDay: e.allDay, start: e.start, end: e.end, alertMinutes: e.alertMinutes)
        }

        /// Aplica estos campos a un evento de la app.
        func apply(to e: inout CalendarEvent) {
            e.title = title
            e.notes = notes
            e.allDay = allDay
            e.alertMinutes = alertMinutes
            if allDay {
                e.start = Calendar.app.startOfDay(for: start)
                e.end = lastDay.adding(days: 1)
            } else {
                e.start = start
                e.end = max(end, start)
            }
        }
    }

    enum Due: Equatable {
        case day(Date)
        case time(Date)
    }

    struct ReminderFields: Equatable {
        var title: String
        var notes: String
        var done: Bool
        var priority: Bool
        var due: Due?

        var fp: String {
            let d: String
            switch due {
            case nil: d = "-"
            case let .day(date): d = "D:" + dayFormat.string(from: date)
            case let .time(date): d = "T:" + minuteFormat.string(from: date)
            }
            return [clean(title), clean(notes), done ? "1" : "0", priority ? "!" : "", d].joined(separator: "|")
        }

        init(title: String, notes: String, done: Bool, priority: Bool, due: Due?) {
            self.title = title
            self.notes = notes
            self.done = done
            self.priority = priority
            self.due = due
        }

        /// Un recordatorio de «Hoy» sin fecha se trata como fechado hoy (ver `AppStore.prepareRemindersForDeviceSync`).
        init(_ r: ReminderItem, today: Date = Date()) {
            let due: Due?
            if let date = r.dueDate {
                due = r.hasAlarm ? .time(date) : .day(Calendar.app.startOfDay(for: date))
            } else {
                due = r.bucket == .today ? .day(Calendar.app.startOfDay(for: today)) : nil
            }
            self.init(title: r.title, notes: r.notes, done: r.isDone, priority: r.priority, due: due)
        }

        func apply(to r: inout ReminderItem, now: Date = Date()) {
            r.title = title
            r.notes = notes
            if done != r.isDone { r.completedAt = done ? now : nil }
            r.isDone = done
            r.priority = priority
            let today = Calendar.app.startOfDay(for: now)
            switch due {
            case nil:
                r.dueDate = nil
                r.hasAlarm = false
                r.bucket = .inbox
            case let .day(date):
                let day = Calendar.app.startOfDay(for: date)
                r.dueDate = day
                r.hasAlarm = false
                r.bucket = day <= today ? .today : (day == today.adding(days: 1) ? .tomorrow : .scheduled)
            case let .time(date):
                r.dueDate = date
                r.hasAlarm = true
                r.bucket = date.isSameDay(now) ? .today : .scheduled
            }
        }
    }
}
