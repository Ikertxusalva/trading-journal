import Foundation

// MARK: - Calendario

struct CalendarEvent: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var start: Date
    var end: Date
    var allDay = false
    var colorIndex = 0
    var notes = ""
    /// Minutos antes del inicio para avisar. nil = sin aviso.
    var alertMinutes: Int? = 10
    /// Enlace con el Calendario del iPhone (nil = solo en la app). Los avisos los da el iPhone.
    var externalKey: String? = nil
}

// MARK: - Recordatorios (bandeja de ideas → hoy / mañana / fecha)

enum ReminderBucket: String, Codable, CaseIterable, Identifiable {
    case inbox, today, tomorrow, scheduled
    var id: String { rawValue }

    var title: String {
        switch self {
        case .inbox: "Bandeja"
        case .today: "Hoy"
        case .tomorrow: "Mañana"
        case .scheduled: "Programado"
        }
    }

    var icon: String {
        switch self {
        case .inbox: "tray"
        case .today: "sun.max"
        case .tomorrow: "sunrise"
        case .scheduled: "calendar"
        }
    }
}

struct ReminderItem: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var notes = ""
    var bucket: ReminderBucket = .inbox
    var dueDate: Date? = nil
    var hasAlarm = false
    var isDone = false
    var createdAt = Date()
    var completedAt: Date? = nil
    var priority = false
    /// Enlace con Recordatorios del iPhone (nil = solo en la app). Los avisos los da el iPhone.
    var externalKey: String? = nil
}

// MARK: - Hábitos, rutinas y retos

enum HabitKind: String, Codable, CaseIterable, Identifiable {
    case check      // sí/no
    case count      // p.ej. 8 vasos de agua
    case minutes    // p.ej. 25 min de foco
    var id: String { rawValue }

    var title: String {
        switch self {
        case .check: "Sí / No"
        case .count: "Contador"
        case .minutes: "Minutos"
        }
    }
}

struct Habit: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var icon: String = "checkmark.circle"
    var colorIndex = 0
    var kind: HabitKind = .check
    var target: Int = 1
    /// Días de la semana activos (1 = domingo … 7 = sábado, como `Calendar`).
    var weekdays: Set<Int> = Set(1...7)
    /// Progreso por día, clave "yyyy-MM-dd".
    @LossyDictionary var log: [String: Int] = [:]
    var createdAt = Date()
    var reminderTime: Date? = nil
}

/// Una rutina es un bloque de hábitos que se ejecuta a una hora (p.ej. "Rutina de mañana").
struct DailyRoutine: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var icon: String = "sun.max"
    var colorIndex = 0
    var time: Date
    var weekdays: Set<Int> = Set(1...7)
    @LossyList var steps: [RoutineStep] = []
    var isActive = true
    /// Pasos completados por día.
    @LossyDictionary var log: [String: Set<UUID>] = [:]
    var notify = true
}

struct RoutineStep: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var minutes: Int = 5
}

enum ChallengeLength: String, Codable, CaseIterable, Identifiable {
    case h24, h48, d7, d21, d30, d66
    var id: String { rawValue }

    var title: String {
        switch self {
        case .h24: "24 Horas"
        case .h48: "48 Horas"
        case .d7: "7 Días"
        case .d21: "21 Días"
        case .d30: "30 Días"
        case .d66: "66 Días"
        }
    }

    var days: Int {
        switch self {
        case .h24: 1
        case .h48: 2
        case .d7: 7
        case .d21: 21
        case .d30: 30
        case .d66: 66
        }
    }

    var subtitle: String {
        switch self {
        case .h24: "Un día perfecto. Demuestra que puedes."
        case .h48: "Dos días seguidos sin fallar."
        case .d7: "Una semana para crear inercia."
        case .d21: "El clásico para instalar un hábito."
        case .d30: "Un mes completo de constancia."
        case .d66: "La media real para automatizar un hábito."
        }
    }
}

struct Challenge: Identifiable, Codable, Hashable {
    var id = UUID()
    var length: ChallengeLength
    var title: String
    var rules: [String]
    var startDate: Date
    /// Días marcados como cumplidos (clave "yyyy-MM-dd").
    @LossySet var completedDays: Set<String> = []
    var failed = false

    var endDate: Date {
        Calendar.current.date(byAdding: .day, value: length.days, to: Calendar.current.startOfDay(for: startDate)) ?? startDate
    }

    var progress: Double {
        Double(completedDays.count) / Double(length.days)
    }

    var isFinished: Bool { completedDays.count >= length.days }
    var isActive: Bool { !failed && !isFinished && Date() < endDate.addingTimeInterval(86_400) }
}

// MARK: - Entrenamiento (adaptado del modelo de openGym)

enum BodyPart: String, Codable, CaseIterable, Identifiable {
    case chest, back, shoulders, upperArms, lowerArms, upperLegs, lowerLegs, waist, cardio, fullBody
    var id: String { rawValue }

    var title: String {
        switch self {
        case .chest: "Pecho"
        case .back: "Espalda"
        case .shoulders: "Hombros"
        case .upperArms: "Brazos"
        case .lowerArms: "Antebrazos"
        case .upperLegs: "Piernas"
        case .lowerLegs: "Gemelos"
        case .waist: "Core"
        case .cardio: "Cardio"
        case .fullBody: "Cuerpo completo"
        }
    }

    var icon: String {
        switch self {
        case .chest: "figure.strengthtraining.traditional"
        case .back: "figure.rower"
        case .shoulders: "figure.arms.open"
        case .upperArms: "dumbbell"
        case .lowerArms: "hand.raised"
        case .upperLegs: "figure.strengthtraining.functional"
        case .lowerLegs: "figure.step.training"
        case .waist: "figure.core.training"
        case .cardio: "figure.run"
        case .fullBody: "figure.cross.training"
        }
    }
}

enum Equipment: String, Codable, CaseIterable, Identifiable {
    case barbell, dumbbell, machine, cable, bodyweight, kettlebell, band, cardioMachine
    var id: String { rawValue }

    var title: String {
        switch self {
        case .barbell: "Barra"
        case .dumbbell: "Mancuernas"
        case .machine: "Máquina"
        case .cable: "Polea"
        case .bodyweight: "Peso corporal"
        case .kettlebell: "Kettlebell"
        case .band: "Banda elástica"
        case .cardioMachine: "Máquina cardio"
        }
    }
}

enum TrackingMode: String, Codable {
    case reps   // series x repeticiones x peso
    case time   // series x segundos
}

struct Exercise: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var bodyPart: BodyPart
    var equipment: Equipment
    var target: String
    var secondary: [String] = []
    var instructions: [String] = []
    var mode: TrackingMode = .reps
    var isCustom = false
    /// Ejercicio personal eliminado que sigue en el historial: no sale en las listas,
    /// pero los entrenos pasados conservan su nombre.
    var archived: Bool? = nil

    var isArchived: Bool { archived == true }
}

/// Ejercicio dentro de una plantilla (rutina de entrenamiento).
struct PlannedExercise: Identifiable, Codable, Hashable {
    var id = UUID()
    var exerciseID: String
    var sets: Int = 3
    var reps: Int = 10
    var seconds: Int = 40
    var weight: Double = 0
    var restSeconds: Int = 90
}

struct WorkoutTemplate: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var emoji: String = "💪"
    @LossyList var exercises: [PlannedExercise] = []
    /// Días de la semana en que toca (1 = domingo … 7 = sábado).
    var weekdays: Set<Int> = []
    var notes = ""
}

struct SetLog: Identifiable, Codable, Hashable {
    var id = UUID()
    var reps: Int = 0
    var weight: Double = 0
    var seconds: Int = 0
    var done = false
    var isWarmup = false
}

struct ExerciseLog: Identifiable, Codable, Hashable {
    var id = UUID()
    var exerciseID: String
    @LossyList var sets: [SetLog]
    var restSeconds: Int = 90
    var note = ""
}

struct WorkoutSession: Identifiable, Codable, Hashable {
    var id = UUID()
    var templateID: UUID?
    var name: String
    var start: Date
    var end: Date?
    @LossyList var exercises: [ExerciseLog]
    var rating: Int? = nil
    /// Copia en la app Salud: nil = no se pidió, false = pendiente, true = guardado.
    var savedToHealth: Bool? = nil

    var volume: Double {
        exercises.flatMap(\.sets).filter(\.done).reduce(0) { $0 + Double($1.reps) * $1.weight }
    }

    var completedSets: Int {
        exercises.flatMap(\.sets).filter(\.done).count
    }

    /// Sufijo de los entrenos en versión suave (día de preparación baja).
    static let lightSuffix = " · suave"
    var isLight: Bool { name.hasSuffix(Self.lightSuffix) }

    var duration: TimeInterval {
        (end ?? Date()).timeIntervalSince(start)
    }
}

struct BodyWeightEntry: Identifiable, Codable, Hashable {
    var id = UUID()
    var date: Date
    var kg: Double
}

// MARK: - Día

struct DayNote: Codable, Hashable {
    var intention = ""
    var water = 0
    var focusMinutes = 0
}

/// Notas de una semana: la revisión del domingo y la intención con la que empieza.
struct WeekNote: Codable, Hashable {
    /// Intención para esta semana (se escribe en la revisión de la anterior).
    var intention = ""
    var wentWell = ""
    var toChange = ""
    /// Cuándo se hizo la revisión de esta semana (nil = pendiente).
    var reviewedAt: Date? = nil

    init() {}

    // Tolerante a campos ausentes, para poder añadir más sin romper copias antiguas.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        intention = (try? c.decodeIfPresent(String.self, forKey: .intention)) ?? ""
        wentWell = (try? c.decodeIfPresent(String.self, forKey: .wentWell)) ?? ""
        toChange = (try? c.decodeIfPresent(String.self, forKey: .toChange)) ?? ""
        reviewedAt = (try? c.decodeIfPresent(Date.self, forKey: .reviewedAt)) ?? nil
    }
}

// MARK: - Utilidades de fecha

enum DayKey {
    static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func of(_ date: Date) -> String { formatter.string(from: date) }
    static func date(_ key: String) -> Date? { formatter.date(from: key) }
}

extension Calendar {
    static var app: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "es_ES")
        c.firstWeekday = 2 // lunes
        return c
    }
}

extension StringProtocol {
    /// "diciembre de 2026" → "Diciembre de 2026" (a diferencia de .capitalized)
    var sentenceCased: String { prefix(1).uppercased() + dropFirst() }
}

extension Date {
    var startOfDay: Date { Calendar.app.startOfDay(for: self) }

    func adding(days: Int) -> Date {
        Calendar.app.date(byAdding: .day, value: days, to: self) ?? self
    }

    func isSameDay(_ other: Date) -> Bool {
        Calendar.app.isDate(self, inSameDayAs: other)
    }

    var weekday: Int { Calendar.app.component(.weekday, from: self) }

    var startOfWeek: Date {
        let c = Calendar.app
        let comps = c.dateComponents([.yearForWeekOfYear, .weekOfYear], from: self)
        return c.date(from: comps) ?? self
    }

    var startOfMonth: Date {
        let c = Calendar.app
        return c.date(from: c.dateComponents([.year, .month], from: self)) ?? self
    }

    func formatted(_ template: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: self)
    }

    var timeString: String { formatted("HH:mm") }
}

extension TimeInterval {
    var clock: String {
        let total = Int(self)
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
}

/// Días de la semana en orden de lunes a domingo, con el índice de `Calendar` (1 = domingo).
enum Weekdays {
    static let ordered: [Int] = [2, 3, 4, 5, 6, 7, 1]
    static func short(_ weekday: Int) -> String {
        ["", "D", "L", "M", "X", "J", "V", "S"][weekday]
    }
    static func name(_ weekday: Int) -> String {
        ["", "Dom", "Lun", "Mar", "Mié", "Jue", "Vie", "Sáb"][weekday]
    }
}
