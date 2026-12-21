import Foundation

// MARK: - Datos compartidos con los widgets
//
// Este archivo se compila dos veces: dentro de la app (librería Ritmo) y dentro
// de la extensión de widgets (Runner/project.yml → RitmoWidgets). Por eso solo
// usa Foundation y no depende de ningún otro tipo de la app.
//
// La app escribe un resumen ligero (`WidgetSnapshot`) en el contenedor del App
// Group; los widgets lo leen. Cuando marcas un hábito desde un widget, la
// extensión actualiza el resumen y deja una «acción pendiente» que la app aplica
// a sus datos la próxima vez que se abre.

struct WidgetSnapshot: Codable, Hashable {
    struct Item: Codable, Hashable, Identifiable {
        var id: String
        var title: String
        var time: Date?
        var end: Date?
        /// event, workout, routine, reminder
        var kind: String
        var colorIndex: Int
        var done: Bool

        var symbol: String {
            switch kind {
            case "workout": "dumbbell.fill"
            case "routine": "repeat"
            case "reminder": "bell.fill"
            default: "calendar"
            }
        }
    }

    struct HabitItem: Codable, Hashable, Identifiable {
        var id: String
        var name: String
        var icon: String
        var colorIndex: Int
        var value: Int
        var target: Int
        var streak: Int

        var isDone: Bool { value >= max(target, 1) }
    }

    struct Workout: Codable, Hashable {
        var nextName: String?
        var nextEmoji: String?
        var nextDate: Date?
        var doneToday = false
        var weekDone = 0
        var weekGoal = 4
        var streakWeeks = 0
        var readiness: Int?
        var readinessLabel: String?
    }

    /// Última noche registrada en Salud (widget «Sueño»).
    struct Sleep: Codable, Hashable {
        var score: Int?
        var label: String?
        var minutes: Int
        var bedtime: Date?
        var wakeTime: Date?
        var deep: Int?
        var rem: Int?
        var core: Int?
        var awake: Int?
        var readiness: Int?
        var readinessLabel: String?

        var hasStages: Bool { (deep ?? 0) + (rem ?? 0) + (core ?? 0) > 0 }
        var durationText: String { "\(minutes / 60)h \(String(format: "%02d", minutes % 60))m" }
    }

    var generatedAt: Date
    /// Día al que se refiere el resumen ("yyyy-MM-dd").
    var dayKey: String
    var userName: String
    /// Cosas del día hechas y totales (hábitos, tareas, entrenos y rutinas).
    var doneCount: Int
    var totalCount: Int
    var habitsDone: Int
    var habitsTotal: Int
    var tasksDone: Int
    var tasksTotal: Int
    var water: Int
    var waterGoal: Int
    /// Agenda de hoy y de mañana, ordenada por hora.
    var agenda: [Item]
    var habits: [HabitItem]
    var workout: Workout
    /// nil sin datos de sueño (o con versiones anteriores de la app).
    var sleep: Sleep? = nil

    var progress: Double { totalCount == 0 ? 0 : min(1, Double(doneCount) / Double(totalCount)) }
    var remaining: Int { max(0, totalCount - doneCount) }

    // MARK: Fechas

    static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func key(_ date: Date) -> String { dayFormatter.string(from: date) }

    /// Fechas redondeadas al segundo: así el resumen se guarda y se lee idéntico.
    static func stamp(_ date: Date) -> Date { Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded()) }
    static func stamp(_ date: Date?) -> Date? { date.map { stamp($0) } }

    /// El resumen tal como debe verse en `date`: si es de otro día, los
    /// hábitos y el progreso vuelven a cero y la agenda pasa a ser la de ese día.
    func adjusted(to date: Date) -> WidgetSnapshot {
        let today = Self.key(date)
        guard today != dayKey else { return self }
        var s = self
        s.dayKey = today
        s.doneCount = 0
        s.habitsDone = 0
        s.tasksDone = 0
        s.water = 0
        s.habits = habits.map { var h = $0; h.value = 0; return h }
        s.agenda = agenda.filter { item in
            guard let t = item.time else { return false }
            return Self.key(t) == today
        }
        s.totalCount = s.agenda.count + s.habits.count
        s.habitsTotal = s.habits.count
        s.workout.doneToday = false
        return s
    }

    /// Lo que queda hoy (sin hacer y con hora a partir de `date`).
    func upcoming(after date: Date, limit: Int = 8) -> [Item] {
        let today = Self.key(date)
        return agenda
            .filter { !$0.done && ($0.end ?? $0.time ?? date) >= date && $0.time.map { Self.key($0) == today } ?? false }
            .prefix(limit)
            .map { $0 }
    }

    /// La siguiente cosa con hora en las próximas 24 h.
    func next(after date: Date) -> Item? {
        agenda.first { !$0.done && ($0.time ?? .distantPast) > date && ($0.time ?? .distantFuture) < date.addingTimeInterval(86_400) }
    }

    /// Ejemplo para la galería de widgets y para cuando aún no hay datos.
    static func sample(now: Date = Date()) -> WidgetSnapshot {
        let cal = Calendar.current
        func at(_ h: Int, _ m: Int = 0, plusDays: Int = 0) -> Date {
            let day = cal.date(byAdding: .day, value: plusDays, to: now) ?? now
            return cal.date(bySettingHour: h, minute: m, second: 0, of: day) ?? stamp(now)
        }
        let agenda: [Item] = [
            Item(id: "1", title: "Rutina de mañana", time: at(7, 30), end: nil, kind: "routine", colorIndex: 3, done: true),
            Item(id: "2", title: "Reunión de equipo", time: at(10), end: at(11), kind: "event", colorIndex: 0, done: false),
            Item(id: "3", title: "Llamar al dentista", time: at(13, 15), end: nil, kind: "reminder", colorIndex: 2, done: false),
            Item(id: "4", title: "Torso · Fuerza", time: at(18, 30), end: at(19, 30), kind: "workout", colorIndex: 1, done: false),
            Item(id: "5", title: "Cena con Laura", time: at(21), end: at(22, 30), kind: "event", colorIndex: 0, done: false),
            Item(id: "6", title: "Rutina de mañana", time: at(7, 30, plusDays: 1), end: nil, kind: "routine", colorIndex: 3, done: false),
        ]
        let habits: [HabitItem] = [
            HabitItem(id: "h1", name: "Caminar", icon: "figure.walk", colorIndex: 1, value: 1, target: 1, streak: 12),
            HabitItem(id: "h2", name: "Leer", icon: "book.fill", colorIndex: 3, value: 0, target: 1, streak: 5),
            HabitItem(id: "h3", name: "Agua", icon: "drop.fill", colorIndex: 0, value: 5, target: 8, streak: 3),
            HabitItem(id: "h4", name: "Meditar", icon: "leaf.fill", colorIndex: 4, value: 1, target: 1, streak: 21),
            HabitItem(id: "h5", name: "Estirar", icon: "figure.cooldown", colorIndex: 2, value: 0, target: 1, streak: 0),
        ]
        return WidgetSnapshot(
            generatedAt: stamp(now), dayKey: key(now), userName: "",
            doneCount: 5, totalCount: 11, habitsDone: 2, habitsTotal: 5, tasksDone: 1, tasksTotal: 3,
            water: 5, waterGoal: 8, agenda: agenda, habits: habits,
            workout: Workout(nextName: "Torso · Fuerza", nextEmoji: "💪", nextDate: at(18, 30), doneToday: false,
                             weekDone: 2, weekGoal: 4, streakWeeks: 3, readiness: 78, readinessLabel: "Entreno moderado"),
            sleep: Sleep(score: 84, label: "Buena", minutes: 452, bedtime: at(23, 12, plusDays: -1), wakeTime: at(7, 4),
                         deep: 68, rem: 104, core: 262, awake: 18, readiness: 78, readinessLabel: "Entreno moderado"))
    }
}

/// Acción hecha desde un widget que la app debe aplicar a sus datos.
struct WidgetPendingAction: Codable, Hashable {
    var habitID: String
    var dayKey: String
    /// Valor final del hábito ese día (idempotente: aplicarla dos veces no cambia nada).
    var value: Int
    var date = Date()
}

// MARK: - Contenedor compartido (App Group)

enum WidgetShared {
    static let defaultGroup = "group.com.ritmo.planner"
    static let kind = (today: "RitmoHoy", habits: "RitmoHabitos", workout: "RitmoEntreno", sleep: "RitmoSueno")

    /// El App Group real. Al instalar con Sideloadly o AltStore el identificador
    /// puede cambiar (se registra con tu Apple ID), así que se lee del perfil de
    /// aprovisionamiento incluido en la app; si no hay perfil, se usa el de siempre.
    static let groupID: String = {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let raw = try? Data(contentsOf: url) else { return defaultGroup }
        return groupID(fromProvision: raw) ?? defaultGroup
    }()

    static func groupID(fromProvision raw: Data) -> String? {
        guard let text = String(data: raw, encoding: .isoLatin1),
              let start = text.range(of: "<?xml"),
              let end = text.range(of: "</plist>", range: start.upperBound..<text.endIndex),
              let xml = String(text[start.lowerBound..<end.upperBound]).data(using: .isoLatin1),
              let plist = try? PropertyListSerialization.propertyList(from: xml, format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String],
              !groups.isEmpty else { return nil }
        return groups.first { $0.localizedCaseInsensitiveContains("ritmo") } ?? groups.first
    }

    /// Carpeta compartida; nil si la app no tiene el App Group (los widgets
    /// muestran entonces un ejemplo y piden abrir Ritmo).
    static var directory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
    }

    static var snapshotURL: URL? { directory?.appendingPathComponent("widget-snapshot.json") }
    static var actionsURL: URL? { directory?.appendingPathComponent("widget-actions.json") }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        return e
    }()
    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }()

    static func encode<T: Encodable>(_ value: T) -> Data? { try? encoder.encode(value) }
    static func decode<T: Decodable>(_ type: T.Type, from data: Data) -> T? { try? decoder.decode(type, from: data) }

    static func readSnapshot() -> WidgetSnapshot? {
        guard let url = snapshotURL, let raw = try? Data(contentsOf: url) else { return nil }
        return decode(WidgetSnapshot.self, from: raw)
    }

    @discardableResult
    static func write(_ snapshot: WidgetSnapshot) -> Bool {
        guard let url = snapshotURL, let raw = encode(snapshot) else { return false }
        return (try? raw.write(to: url, options: .atomic)) != nil
    }

    static func readActions() -> [WidgetPendingAction] {
        guard let url = actionsURL, let raw = try? Data(contentsOf: url) else { return [] }
        return decode([WidgetPendingAction].self, from: raw) ?? []
    }

    static func writeActions(_ actions: [WidgetPendingAction]) {
        guard let url = actionsURL else { return }
        if actions.isEmpty {
            try? FileManager.default.removeItem(at: url)
        } else if let raw = encode(actions) {
            try? raw.write(to: url, options: .atomic)
        }
    }

    /// Marca o desmarca un hábito desde el widget: actualiza el resumen al
    /// momento (para que el widget lo refleje) y guarda la acción para la app.
    static func toggleHabit(id: String, dayKey: String) {
        guard var snapshot = readSnapshot()?.adjusted(to: Date()),
              let index = snapshot.habits.firstIndex(where: { $0.id == id }) else { return }
        snapshot = toggled(snapshot, habitAt: index)
        let value = snapshot.habits[index].value
        write(snapshot)
        var actions = readActions().filter { !($0.habitID == id && $0.dayKey == dayKey) }
        actions.append(WidgetPendingAction(habitID: id, dayKey: dayKey, value: value))
        writeActions(actions)
    }

    /// Lógica pura del cambio (la usan el widget y las pruebas).
    static func toggled(_ snapshot: WidgetSnapshot, habitAt index: Int) -> WidgetSnapshot {
        var s = snapshot
        var habit = s.habits[index]
        let wasDone = habit.isDone
        // Un contador suma uno; un hábito de marcar se alterna.
        if habit.target > 1 {
            habit.value = wasDone ? 0 : habit.value + 1
        } else {
            habit.value = wasDone ? 0 : 1
        }
        s.habits[index] = habit
        let nowDone = habit.isDone
        if nowDone != wasDone {
            s.habitsDone += nowDone ? 1 : -1
            s.doneCount = min(s.totalCount, max(0, s.doneCount + (nowDone ? 1 : -1)))
        }
        return s
    }
}
