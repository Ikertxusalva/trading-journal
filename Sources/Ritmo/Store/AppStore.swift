import Foundation
import SwiftUI

enum Appearance: Int, Codable, CaseIterable, Identifiable {
    case system, light, dark
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .system: "Sistema"
        case .light: "Claro"
        case .dark: "Oscuro"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Todo el estado de la app, persistido como JSON en el directorio de documentos.
/// La decodificación tolera campos ausentes para migrar datos de versiones anteriores.
struct AppData: Codable, Equatable {
    var userName = ""
    var events: [CalendarEvent] = []
    var reminders: [ReminderItem] = []
    var habits: [Habit] = []
    var routines: [DailyRoutine] = []
    var challenges: [Challenge] = []
    var templates: [WorkoutTemplate] = []
    var sessions: [WorkoutSession] = []
    var bodyWeights: [BodyWeightEntry] = []
    var customExercises: [Exercise] = []
    var days: [String: DayNote] = [:]
    var waterGoal = 8
    var focusGoal = 60
    var seeded = false
    // v2
    var appearance: Appearance = .system
    var onboarded = false
    var weightIncrement = 2.5
    var hapticsEnabled = true
    // v3: DetoxM
    var usage: [String: UsageDay] = [:]
    var appCategories: [String: AppCategory] = [:]
    var detoxSessions: [DetoxSession] = []
    var dailyLimitMinutes = 180
    var screenTimeLinked = false
    // v3: Salud
    var health: HealthSnapshot? = nil
    var healthLinked = false
    /// Guardar cada entreno terminado en la app Salud.
    var saveWorkoutsToHealth = true
    /// Aviso el domingo por la tarde para hacer la revisión semanal.
    var weeklyReviewReminder = true
    /// Aviso 30 min antes de tu hora habitual de acostarte (calculada con Salud).
    var bedtimeReminder = true
    var stepGoal = 8000
    var weeklyWorkoutGoal = 4
    // v3.2: revisión semanal (clave = DayKey del lunes de la semana)
    var weeks: [String: WeekNote] = [:]

    /// Versión del formato guardado. Súbela cuando un cambio haga que una versión
    /// anterior de la app no pueda leer y volver a guardar tus datos sin perder nada
    /// (por ejemplo, un valor nuevo en un enum o una lista nueva que no debe vaciarse).
    /// Los archivos sin este campo (anteriores a que existiera) son de la versión 1.
    static let currentFormatVersion = 1
    static let formatVersionKey = "formatVersion"
    /// Siempre se guarda la versión de esta app (lo que se lee de un archivo no se conserva).
    let formatVersion = AppData.currentFormatVersion

    init() {}

    /// Versión del formato de unos datos en JSON, sin decodificarlos. Sin campo → 1.
    static func formatVersion(of raw: Data) -> Int {
        let object = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any]
        return (object?[formatVersionKey] as? Int) ?? 1
    }

    enum CodingKeys: String, CodingKey {
        case userName, events, reminders, habits, routines, challenges, templates, sessions, bodyWeights
        case customExercises, days, waterGoal, focusGoal, seeded, appearance, onboarded, weightIncrement, hapticsEnabled
        case usage, appCategories, detoxSessions, dailyLimitMinutes, screenTimeLinked
        case health, healthLinked, saveWorkoutsToHealth, weeklyReviewReminder, stepGoal, weeklyWorkoutGoal
        case bedtimeReminder
        case weeks
        case formatVersion
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let log = decoder.userInfo[.decodeLog] as? DecodeLog
        // Un campo suelto ilegible vuelve a su valor por defecto, pero se apunta en `log`
        // para guardar el original en Copias y avisar (si no, se perdería al reescribir).
        func v<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            guard c.contains(key) else { return fallback }
            do {
                return try c.decodeIfPresent(T.self, forKey: key) ?? fallback
            } catch {
                log?.note(key.stringValue, error)
                return fallback
            }
        }
        // Listas y diccionarios se leen elemento a elemento: uno ilegible se descarta
        // (y se apunta en `log`), pero no vacía su lista.
        func list<T: Decodable>(_ key: CodingKeys) -> [T] { c.lossyList(key, log: log) }
        func dict<T: Decodable>(_ key: CodingKeys) -> [String: T] { c.lossyDictionary(key, log: log) }
        userName = v(.userName, "")
        events = list(.events)
        reminders = list(.reminders)
        habits = list(.habits)
        routines = list(.routines)
        challenges = list(.challenges)
        templates = list(.templates)
        sessions = list(.sessions)
        bodyWeights = list(.bodyWeights)
        customExercises = list(.customExercises)
        days = dict(.days)
        waterGoal = v(.waterGoal, 8)
        focusGoal = v(.focusGoal, 60)
        seeded = v(.seeded, false)
        appearance = v(.appearance, .system)
        // Quien ya usaba la v1 no necesita ver el onboarding.
        onboarded = v(.onboarded, seeded)
        weightIncrement = v(.weightIncrement, 2.5)
        hapticsEnabled = v(.hapticsEnabled, true)
        usage = dict(.usage)
        appCategories = dict(.appCategories)
        detoxSessions = list(.detoxSessions)
        dailyLimitMinutes = v(.dailyLimitMinutes, 180)
        screenTimeLinked = v(.screenTimeLinked, false)
        health = v(.health, nil)
        healthLinked = v(.healthLinked, false)
        saveWorkoutsToHealth = v(.saveWorkoutsToHealth, true)
        weeklyReviewReminder = v(.weeklyReviewReminder, true)
        bedtimeReminder = v(.bedtimeReminder, true)
        stepGoal = v(.stepGoal, 8000)
        weeklyWorkoutGoal = v(.weeklyWorkoutGoal, 4)
        weeks = dict(.weeks)
    }
}

// MARK: - Lectura tolerante

/// Lo que no se pudo leer al decodificar tus datos: elementos descartados por tipo.
final class DecodeLog {
    private(set) var dropped: [String: Int] = [:]
    private(set) var errors: [String] = []
    var total: Int { dropped.values.reduce(0, +) }

    func note(_ field: String, _ error: Error) {
        dropped[field, default: 0] += 1
        let detail = "\(field): \(Self.describe(error))"
        errors.append(detail)
        DataLog.logger.error("Elemento ilegible descartado · \(detail, privacy: .private)")
    }

    private static func describe(_ error: Error) -> String {
        switch error as? DecodingError {
        case .dataCorrupted(let c), .typeMismatch(_, let c), .valueNotFound(_, let c), .keyNotFound(_, let c):
            let path = c.codingPath.map { $0.intValue.map(String.init) ?? $0.stringValue }.joined(separator: ".")
            return "\(path): \(c.debugDescription)"
        default:
            return "\(error)"
        }
    }
}

extension CodingUserInfoKey {
    static let decodeLog = CodingUserInfoKey(rawValue: "lifeos.decodeLog")!
}

struct AnyCodingKey: CodingKey {
    var stringValue: String
    var intValue: Int?
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { self.stringValue = String(intValue); self.intValue = intValue }
}

/// Consume un valor cualquiera sin leerlo (para saltar un elemento ilegible).
private struct SkipValue: Decodable {
    init(from decoder: Decoder) throws {}
}

extension KeyedDecodingContainer {
    func lossyList<T: Decodable>(_ key: Key, log: DecodeLog?) -> [T] {
        guard contains(key), (try? decodeNil(forKey: key)) != true else { return [] }
        guard var items = try? nestedUnkeyedContainer(forKey: key) else {
            log?.note(key.stringValue, DecodingError.typeMismatch([T].self, .init(codingPath: codingPath + [key],
                                                                                    debugDescription: "No es una lista")))
            return []
        }
        var out: [T] = []
        while !items.isAtEnd {
            let index = items.currentIndex
            do {
                out.append(try items.decode(T.self))
            } catch {
                log?.note(key.stringValue, error)
                // Saltar el elemento; si ni eso avanza, se para para no quedarse en bucle.
                if (try? items.decode(SkipValue.self)) == nil || items.currentIndex == index { break }
            }
        }
        return out
    }

    func lossyDictionary<T: Decodable>(_ key: Key, log: DecodeLog?) -> [String: T] {
        guard contains(key), (try? decodeNil(forKey: key)) != true else { return [:] }
        guard let items = try? nestedContainer(keyedBy: AnyCodingKey.self, forKey: key) else {
            log?.note(key.stringValue, DecodingError.typeMismatch([String: T].self, .init(codingPath: codingPath + [key],
                                                                                            debugDescription: "No es un diccionario")))
            return [:]
        }
        var out: [String: T] = [:]
        for k in items.allKeys {
            do { out[k.stringValue] = try items.decode(T.self, forKey: k) } catch { log?.note(key.stringValue, error) }
        }
        return out
    }
}

extension AppData {
    /// Lee tus datos apuntando lo que se descarta. nil si no es un objeto JSON
    /// (archivo dañado, cortado o que no es de Life OS).
    static func decodeReporting(_ raw: Data, dateStrategy: JSONDecoder.DateDecodingStrategy = .deferredToDate) -> (AppData, DecodeLog)? {
        guard (try? JSONSerialization.jsonObject(with: raw)) is [String: Any] else { return nil }
        let log = DecodeLog()
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = dateStrategy
        decoder.userInfo[.decodeLog] = log
        guard let data = try? decoder.decode(AppData.self, from: raw) else { return nil }
        return (data, log)
    }
}

/// Mensaje temporal con opción de deshacer.
struct Toast: Identifiable {
    let id = UUID()
    var message: String
    var icon: String = "checkmark.circle.fill"
    var undo: (() -> Void)? = nil
}

@MainActor
final class AppStore: ObservableObject {
    @Published var data: AppData {
        didSet {
            scheduleSave()
            // Lo propio del dispositivo (Salud, Tiempo de uso) no se sube: no cuenta como cambio.
            if Self.changesSyncedData(from: oldValue, to: data) { noteLocalChangeForSync() }
            if oldValue.events != data.events || oldValue.reminders != data.reminders {
                noteLocalChangeForDevice()
            }
        }
    }
    /// Sesión de entrenamiento en curso (se guarda también para sobrevivir a un cierre).
    @Published var activeSession: WorkoutSession? {
        didSet {
            saveActiveSession()
            updateWorkoutActivity()
        }
    }
    /// Fin del descanso entre series en curso (para la actividad en directo).
    var workoutRestEnd: Date?
    /// Récords del último entreno terminado (para mostrarlos al cerrarlo).
    @Published var lastWorkoutRecords: [RecordHit] = []
    /// Entreno del que salen esos récords: si se borra (o se reemplazan los datos), dejan de mostrarse.
    var lastWorkoutRecordsSession: UUID?

    @Published var toast: Toast?
    /// Pestaña que debe abrirse (la piden Siri y los Atajos).
    @Published var requestedTab: AppTab?
    /// Abrir a pantalla completa el entreno en curso (lo pide Siri).
    @Published var openActiveWorkout = false

    /// Estado de la sincronización con la cuenta (Ajustes → Cuenta).
    @Published var syncState = SyncState()
    var syncTask: Task<Void, Never>?
    /// true mientras se aplican datos bajados de la nube (no cuentan como cambios).
    var applyingRemote = false
    /// Con qué se sincroniza: Supabase en la app; nada en memoria (el diagnóstico pone una red simulada).
    var syncEnvironment: SyncEnvironment?
    /// Se pidió sincronizar (o cambiaron los datos) durante una sincronización: se repite al terminar.
    var syncAgain = false
    /// Antes de la próxima subida, guardar en Copias la versión de tu cuenta (tras restaurar una copia).
    var keepAccountCopyOnNextUpload = false
    /// > 0 mientras la app cambia algo por su cuenta (ver `automaticChange`).
    var automaticChangeDepth = 0
    /// Reintentos seguidos tras un error de sincronización (para esperar cada vez más).
    var syncRetryAttempt = 0

    /// Problema al abrir tus datos. Mientras no se resuelva no se siembran datos de
    /// ejemplo, no se escriben copias y no se sincroniza (ver AppStore+DataSafety).
    @Published var dataProblem: DataProblem?
    /// Elementos que no se pudieron leer al abrir, por tipo (para Diagnóstico).
    var droppedOnLoad: [String: Int] = [:]
    /// Aviso que se muestra una vez al terminar el arranque.
    var pendingDataNotice: String?
    /// Dónde se recuerdan el último incidente y los elementos omitidos (nil en memoria).
    var recordsDefaults: UserDefaults?
    /// Último «no se pudieron abrir tus datos» y cómo se resolvió (para Diagnóstico).
    var dataIncident: DataIncident? {
        didSet { DataRecords.save(dataIncident, key: DataRecords.incidentKey, in: recordsDefaults) }
    }
    /// Últimos elementos omitidos al abrir (para Diagnóstico).
    var dropReport: DropReport? {
        didSet { DataRecords.save(dropReport, key: DataRecords.dropKey, in: recordsDefaults) }
    }

    /// Estado de la sincronización con el Calendario y Recordatorios del iPhone.
    @Published var deviceSyncState = DeviceSyncState()
    var deviceSyncTask: Task<Void, Never>?
    /// true mientras se aplican cambios traídos del iPhone.
    var applyingDevice = false

    /// El almacén de la app: lo comparten la interfaz y las órdenes de Siri.
    static let live = AppStore()
    private var toastTask: Task<Void, Never>?

    /// Dónde se guardan los datos. `.memory` no lee ni escribe en disco
    /// (diagnóstico, tests y pruebas de interfaz: nunca tocan tus datos reales).
    /// `.directory` lee y escribe `ritmo.json` en esa carpeta como en la app, pero sin
    /// widgets, Salud, copias automáticas ni cuenta (pruebas del arranque y del guardado).
    enum Storage: Equatable { case documents, memory, directory(URL) }

    let storage: Storage
    private let fileURL: URL?
    private let activeURL: URL?
    private var saveTask: Task<Void, Never>?
    /// Último resumen enviado a los widgets (para no recargarlos sin cambios).
    var lastWidgetSnapshot: WidgetSnapshot?

    init(storage: Storage = .documents) {
        self.storage = storage
        let dir: URL
        switch storage {
        case .memory:
            fileURL = nil
            activeURL = nil
            data = AppData()
            data.seeded = true
            data.onboarded = true
            return
        case .documents:
            syncEnvironment = .live()
            recordsDefaults = .standard
            dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        case .directory(let folder):
            dir = folder
        }
        let fileURL = dir.appendingPathComponent("ritmo.json")
        let activeURL = dir.appendingPathComponent("ritmo-active-workout.json")
        self.fileURL = fileURL
        self.activeURL = activeURL
        let outcome = DataLoad.load(fileURL: fileURL, backupDir: dir.appendingPathComponent("Copias", isDirectory: true))
        let start = Self.startingData(for: outcome)
        data = start.data
        dataProblem = outcome.problem
        droppedOnLoad = outcome.dropped
        if let defaults = recordsDefaults {
            dataIncident = DataRecords.load(DataRecords.incidentKey, from: defaults)
            dropReport = DataRecords.load(DataRecords.dropKey, from: defaults)
        }
        recordLoad(outcome)
        if let raw = try? Data(contentsOf: activeURL) {
            activeSession = try? JSONDecoder().decode(WorkoutSession.self, from: raw)
        }
        if start.seed { seed() }
        if outcome.droppedTotal > 0 {
            pendingDataNotice = DataTexts.droppedItems(outcome.droppedTotal)
            // Con el original ya a salvo en Copias, se reescribe limpio para avisar una sola vez.
            if outcome.keptOriginal != nil { saveNow() }
        }
        restoreSyncPause()
        applyLaunchArguments()
        applyWidgetActions()
        publishWidgets()
    }

    /// Con qué datos arranca la app según cómo fue la lectura del archivo, y si se
    /// siembran los de ejemplo. Con un problema al abrir nunca se siembra encima:
    /// la app espera a que elijas qué hacer.
    static func startingData(for outcome: DataLoadOutcome) -> (data: AppData, seed: Bool) {
        var data = outcome.data ?? AppData()
        if outcome.problem != nil {
            data.seeded = true
            data.onboarded = true
            return (data, false)
        }
        return (data, !data.seeded)
    }

    /// Almacén para las pruebas de interfaz (`-uitest`): en memoria y con datos de ejemplo.
    static func forUITests() -> AppStore {
        let store = AppStore(storage: .memory)
        store.loadDemo()
        store.data.healthLinked = false
        return store
    }

    /// Ruta del archivo de datos (nil en memoria).
    var dataFileURL: URL? { fileURL }

    // MARK: Persistencia

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        guard !writesBlocked, let fileURL, let raw = try? JSONEncoder().encode(data) else { return }
        try? raw.write(to: fileURL, options: .atomic)
        publishWidgets()
    }

    private func saveActiveSession() {
        guard let activeURL else { return }
        if let activeSession, let raw = try? JSONEncoder().encode(activeSession) {
            try? raw.write(to: activeURL, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: activeURL)
        }
    }

    // MARK: Toast / deshacer

    func show(_ message: String, icon: String = "checkmark.circle.fill", duration: TimeInterval = 3.5,
              undo: (() -> Void)? = nil) {
        toast = Toast(message: message, icon: icon, undo: undo)
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.toast = nil
        }
    }

    func performUndo() {
        toast?.undo?()
        toast = nil
    }

    /// Ejecuta un cambio y ofrece deshacerlo restaurando el estado anterior.
    func undoable(_ message: String, icon: String = "trash", _ change: () -> Void) {
        let snapshot = data
        change()
        show(message, icon: icon) { [weak self] in
            self?.data = snapshot
            self?.rescheduleAllNotifications()
        }
    }

    func rescheduleAllNotifications() {
        data.events.forEach(NotificationService.schedule(event:))
        data.reminders.forEach(NotificationService.schedule(reminder:))
        data.habits.forEach(NotificationService.schedule(habit:))
        data.routines.forEach(NotificationService.schedule(routine:))
        scheduleWeeklyReviewReminder()
        scheduleBedtimeReminder()
    }

    // MARK: Captura inteligente

    /// Crea un evento o recordatorio a partir de una frase ya interpretada.
    @discardableResult
    func capture(_ parsed: SmartParse, as kind: SmartParse.Kind) -> String {
        switch kind {
        case .event:
            let start = parsed.date ?? Calendar.app.date(bySettingHour: min(22, Calendar.app.component(.hour, from: Date()) + 1),
                                                         minute: 0, second: 0, of: Date())!
            var ev = CalendarEvent(title: parsed.title, start: start,
                                   end: start.addingTimeInterval(TimeInterval(parsed.durationMinutes * 60)))
            ev.allDay = !parsed.hasTime
            if ev.allDay { ev.end = start.adding(days: 1); ev.alertMinutes = nil }
            upsert(ev)
            return "Evento creado · \(parsed.summary.isEmpty ? "hoy" : parsed.summary)"
        case .reminder:
            var r = ReminderItem(title: parsed.title)
            r.priority = parsed.priority
            if let date = parsed.date {
                r.dueDate = date
                r.hasAlarm = parsed.hasTime
                if date.isSameDay(Date()) { r.bucket = .today }
                else if date.isSameDay(Date().adding(days: 1)) && !parsed.hasTime { r.bucket = .tomorrow }
                else { r.bucket = .scheduled }
            }
            upsert(r)
            return r.dueDate == nil ? "Guardado en la bandeja" : "Recordatorio · \(parsed.summary)"
        }
    }

    // MARK: Siguiente cosa del día

    /// Próximo elemento con hora (evento, rutina o recordatorio con alarma) en las próximas 24 h.
    func nextUp(now: Date = Date()) -> AgendaItem? {
        let candidates = agenda(on: now) + agenda(on: now.adding(days: 1))
        return candidates
            .filter { !$0.done && ($0.time ?? .distantPast) > now && ($0.time ?? .distantPast) < now.addingTimeInterval(86_400) }
            .min { ($0.time ?? .distantFuture) < ($1.time ?? .distantFuture) }
    }

    // MARK: Exportar

    func exportURL() -> URL? {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        guard let raw = try? enc.encode(data) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ritmo-copia-\(DayKey.of(Date())).json")
        try? raw.write(to: url, options: .atomic)
        return url
    }

    func resetAll() {
        // Borrar tus datos de la app no borra nada en el Calendario ni Recordatorios del iPhone.
        forgetDeviceLinks()
        let appearance = data.appearance
        data = AppData()
        data.appearance = appearance
        data.onboarded = true
        data.seeded = true
        activeSession = nil
    }

    private func seed() {
        let today = Date().startOfDay
        let cal = Calendar.app
        func at(_ h: Int, _ m: Int = 0, _ day: Date = today) -> Date {
            cal.date(bySettingHour: h, minute: m, second: 0, of: day) ?? day
        }
        data.habits = [
            Habit(name: "Beber agua", icon: "drop.fill", colorIndex: 0, kind: .count, target: 8),
            Habit(name: "Leer 20 páginas", icon: "book.fill", colorIndex: 3),
            Habit(name: "Meditar", icon: "leaf.fill", colorIndex: 1, kind: .minutes, target: 10),
        ]
        data.routines = [
            DailyRoutine(name: "Rutina de mañana", icon: "sunrise.fill", colorIndex: 2, time: at(7), steps: [
                RoutineStep(title: "Vaso de agua", minutes: 1),
                RoutineStep(title: "Estiramientos", minutes: 10),
                RoutineStep(title: "Planificar el día", minutes: 5),
            ], isActive: false),
        ]
        data.events = [
            CalendarEvent(title: "Revisión semanal", start: at(18, 30), end: at(19, 0), colorIndex: 3),
        ]
        data.reminders = [
            ReminderItem(title: "Comprar zapatillas para correr"),
            ReminderItem(title: "Llamar a mamá", bucket: .today),
        ]
        data.seeded = true
    }

    // MARK: Día

    func day(_ date: Date) -> DayNote {
        data.days[DayKey.of(date)] ?? DayNote()
    }

    func updateDay(_ date: Date, _ change: (inout DayNote) -> Void) {
        var note = day(date)
        change(&note)
        data.days[DayKey.of(date)] = note
    }

    // MARK: Calendario

    func events(on date: Date) -> [CalendarEvent] {
        let start = date.startOfDay, end = start.adding(days: 1)
        return data.events
            .filter { $0.start < end && $0.end > start || ($0.allDay && $0.start.isSameDay(date)) }
            .sorted { $0.start < $1.start }
    }

    func upsert(_ event: CalendarEvent) {
        if let i = data.events.firstIndex(where: { $0.id == event.id }) {
            data.events[i] = event
        } else {
            data.events.append(event)
        }
        NotificationService.schedule(event: event)
    }

    func delete(_ event: CalendarEvent) {
        undoable("Evento eliminado") {
            data.events.removeAll { $0.id == event.id }
        }
        NotificationService.cancel(id: event.id)
    }

    /// Cosas que pasan en un día: eventos, entrenos programados, recordatorios con fecha.
    func agenda(on date: Date) -> [AgendaItem] {
        var items: [AgendaItem] = events(on: date).map {
            AgendaItem(id: $0.id, title: $0.title, time: $0.allDay ? nil : $0.start, end: $0.end,
                       kind: .event, colorIndex: $0.colorIndex)
        }
        for t in data.templates where t.weekdays.contains(date.weekday) {
            let done = data.sessions.contains { $0.templateID == t.id && $0.start.isSameDay(date) }
            items.append(AgendaItem(id: t.id, title: "\(t.emoji) \(t.name)", time: nil, end: nil,
                                    kind: .workout, colorIndex: 5, done: done))
        }
        for r in data.routines where r.isActive && r.weekdays.contains(date.weekday) {
            let time = Calendar.app.date(
                bySettingHour: Calendar.app.component(.hour, from: r.time),
                minute: Calendar.app.component(.minute, from: r.time), second: 0, of: date)
            items.append(AgendaItem(id: r.id, title: r.name, time: time, end: nil, kind: .routine,
                                    colorIndex: r.colorIndex, done: routineProgress(r, on: date) >= 1))
        }
        for rem in data.reminders where !rem.isDone {
            if let due = rem.dueDate, due.isSameDay(date) {
                items.append(AgendaItem(id: rem.id, title: rem.title, time: rem.hasAlarm ? due : nil, end: nil,
                                        kind: .reminder, colorIndex: 2))
            } else if rem.dueDate == nil, date.isSameDay(Date()), rem.bucket == .today {
                items.append(AgendaItem(id: rem.id, title: rem.title, time: nil, end: nil, kind: .reminder, colorIndex: 2))
            }
        }
        return items.sorted {
            switch ($0.time, $1.time) {
            case let (a?, b?): return a < b
            case (nil, _?): return true
            case (_?, nil): return false
            default: return $0.title < $1.title
            }
        }
    }

    func hasActivity(on date: Date) -> Bool {
        !events(on: date).isEmpty
            || data.sessions.contains { $0.start.isSameDay(date) }
            || data.reminders.contains { $0.dueDate.map { $0.isSameDay(date) } ?? false }
    }

    // MARK: Recordatorios

    func addReminder(_ title: String, bucket: ReminderBucket = .inbox) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var item = ReminderItem(title: trimmed, bucket: bucket)
        if bucket == .tomorrow { item.dueDate = Date().adding(days: 1).startOfDay }
        data.reminders.insert(item, at: 0)
    }

    func upsert(_ reminder: ReminderItem) {
        if let i = data.reminders.firstIndex(where: { $0.id == reminder.id }) {
            data.reminders[i] = reminder
        } else {
            data.reminders.insert(reminder, at: 0)
        }
        NotificationService.schedule(reminder: reminder)
    }

    func move(_ reminder: ReminderItem, to bucket: ReminderBucket) {
        var r = reminder
        r.bucket = bucket
        switch bucket {
        case .today: r.dueDate = r.hasAlarm ? r.dueDate : nil
        case .tomorrow: r.dueDate = Date().adding(days: 1).startOfDay
        case .inbox: r.dueDate = nil; r.hasAlarm = false
        case .scheduled: if r.dueDate == nil { r.dueDate = Date().adding(days: 1) }
        }
        upsert(r)
    }

    func toggle(_ reminder: ReminderItem) {
        var r = reminder
        r.isDone.toggle()
        r.completedAt = r.isDone ? Date() : nil
        upsert(r)
        if r.isDone { NotificationService.cancel(id: r.id) }
    }

    func delete(_ reminder: ReminderItem) {
        undoable("Recordatorio eliminado") {
            data.reminders.removeAll { $0.id == reminder.id }
        }
        NotificationService.cancel(id: reminder.id)
    }

    /// Aplaza al día siguiente conservando la hora.
    func postpone(_ reminder: ReminderItem) {
        var r = reminder
        let base = max(r.dueDate ?? Date(), Date())
        r.dueDate = r.hasAlarm ? base.adding(days: 1) : Date().adding(days: 1).startOfDay
        r.bucket = r.hasAlarm ? .scheduled : .tomorrow
        upsert(r)
        show("Aplazado a mañana", icon: "arrow.uturn.forward.circle.fill")
    }

    /// Mueve "Mañana" a "Hoy" cuando cambia el día. Lo hace la app sola: no cuenta
    /// como cambio tuyo para la sincronización (ver `automaticChange`).
    func rollOverReminders(now: Date = Date()) {
        let today = now.startOfDay
        automaticChange {
            for i in data.reminders.indices where data.reminders[i].bucket == .tomorrow {
                if let due = data.reminders[i].dueDate, due <= today {
                    data.reminders[i].bucket = .today
                }
            }
        }
    }

    // MARK: Hábitos

    func habitValue(_ habit: Habit, on date: Date) -> Int {
        habit.log[DayKey.of(date)] ?? 0
    }

    func isHabitDue(_ habit: Habit, on date: Date) -> Bool {
        habit.weekdays.contains(date.weekday)
    }

    /// Día desde el que cuenta un hábito: cuando se creó o su primer registro, lo que sea antes.
    /// (Un historial restaurado o importado puede ser anterior a la fecha de creación.)
    func habitStart(_ habit: Habit) -> Date {
        let firstLog = habit.log.compactMap { $0.value > 0 ? DayKey.date($0.key) : nil }.min()
        return min(habit.createdAt, firstLog ?? habit.createdAt).startOfDay
    }

    /// Proporción de hábitos cumplidos un día (0…1), o nil si ese día no tocaba ninguno.
    func habitCompletion(on date: Date) -> Double? {
        let day = date.startOfDay
        let due = data.habits.filter { isHabitDue($0, on: day) && habitStart($0) <= day }
        guard !due.isEmpty else { return nil }
        let done = due.filter { habitValue($0, on: day) >= $0.target }.count
        return Double(done) / Double(due.count)
    }

    func bumpHabit(_ habit: Habit, on date: Date = Date(), by delta: Int = 1) {
        guard let i = data.habits.firstIndex(where: { $0.id == habit.id }) else { return }
        let key = DayKey.of(date)
        let current = data.habits[i].log[key] ?? 0
        if habit.kind == .check {
            data.habits[i].log[key] = current >= 1 ? 0 : 1
        } else {
            data.habits[i].log[key] = max(0, current + delta)
        }
    }

    func habitStreak(_ habit: Habit) -> Int {
        var streak = 0
        var date = Date().startOfDay
        // Si hoy aún no está hecho, empieza a contar desde ayer.
        if habitValue(habit, on: date) < habit.target { date = date.adding(days: -1) }
        for _ in 0..<366 {
            if !isHabitDue(habit, on: date) { date = date.adding(days: -1); continue }
            if habitValue(habit, on: date) >= habit.target {
                streak += 1
                date = date.adding(days: -1)
            } else { break }
        }
        return streak
    }

    func upsert(_ habit: Habit) {
        if let i = data.habits.firstIndex(where: { $0.id == habit.id }) {
            data.habits[i] = habit
        } else {
            data.habits.append(habit)
        }
        NotificationService.schedule(habit: habit)
    }

    func delete(_ habit: Habit) {
        undoable("Hábito eliminado") {
            data.habits.removeAll { $0.id == habit.id }
        }
        NotificationService.cancel(id: habit.id)
    }

    // MARK: Rutinas diarias

    func routineProgress(_ routine: DailyRoutine, on date: Date) -> Double {
        guard !routine.steps.isEmpty else { return 0 }
        let done = routine.log[DayKey.of(date)]?.count ?? 0
        return Double(done) / Double(routine.steps.count)
    }

    func toggleStep(_ step: RoutineStep, in routine: DailyRoutine, on date: Date = Date()) {
        guard let i = data.routines.firstIndex(where: { $0.id == routine.id }) else { return }
        let key = DayKey.of(date)
        var set = data.routines[i].log[key] ?? []
        if set.contains(step.id) { set.remove(step.id) } else { set.insert(step.id) }
        data.routines[i].log[key] = set
    }

    func upsert(_ routine: DailyRoutine) {
        if let i = data.routines.firstIndex(where: { $0.id == routine.id }) {
            data.routines[i] = routine
        } else {
            data.routines.append(routine)
        }
        NotificationService.schedule(routine: routine)
    }

    func delete(_ routine: DailyRoutine) {
        undoable("Rutina eliminada") {
            data.routines.removeAll { $0.id == routine.id }
        }
        NotificationService.cancel(id: routine.id)
    }

    // MARK: Retos

    func activeChallenge(_ length: ChallengeLength) -> Challenge? {
        data.challenges.first { $0.length == length && $0.isActive }
    }

    func start(_ challenge: Challenge) {
        data.challenges.append(challenge)
    }

    func toggleChallengeDay(_ challenge: Challenge, date: Date = Date()) {
        guard let i = data.challenges.firstIndex(where: { $0.id == challenge.id }) else { return }
        let key = DayKey.of(date)
        if data.challenges[i].completedDays.contains(key) {
            data.challenges[i].completedDays.remove(key)
        } else {
            data.challenges[i].completedDays.insert(key)
        }
    }

    func abandon(_ challenge: Challenge) {
        guard let i = data.challenges.firstIndex(where: { $0.id == challenge.id }) else { return }
        data.challenges[i].failed = true
    }

    // MARK: Entrenamiento

    /// Ejercicios que se pueden elegir: la biblioteca y los personales que no se han eliminado.
    var exercises: [Exercise] { ExerciseLibrary.all + data.customExercises.filter { !$0.isArchived } }

    func exercise(_ id: String) -> Exercise? {
        ExerciseLibrary.byID[id] ?? data.customExercises.first { $0.id == id }
    }

    func upsert(_ template: WorkoutTemplate) {
        if let i = data.templates.firstIndex(where: { $0.id == template.id }) {
            data.templates[i] = template
        } else {
            data.templates.append(template)
        }
    }

    func delete(_ template: WorkoutTemplate) {
        undoable("Rutina de entreno eliminada") {
            data.templates.removeAll { $0.id == template.id }
        }
    }

    func install(_ plan: StarterPlan) {
        for t in plan.templates {
            var copy = t
            copy.id = UUID()
            copy.exercises = t.exercises.map { var e = $0; e.id = UUID(); return e }
            data.templates.append(copy)
        }
    }

    /// Último registro de un ejercicio, para precargar pesos y repeticiones.
    func lastLog(for exerciseID: String) -> ExerciseLog? {
        for s in data.sessions.sorted(by: { $0.start > $1.start }) {
            if let log = s.exercises.first(where: { $0.exerciseID == exerciseID && $0.sets.contains(where: \.done) }) {
                return log
            }
        }
        return nil
    }

    /// `lighter`: versión suave para días de preparación baja (ver `AppStore+Training`).
    func startWorkout(from template: WorkoutTemplate?, lighter: Bool = false) {
        guard activeSession == nil else { return }
        var logs: [ExerciseLog] = (template?.exercises ?? []).map { planned in
            let previous = lastLog(for: planned.exerciseID)?.sets.filter(\.done)
            let sets = (0..<planned.sets).map { idx -> SetLog in
                let prev = previous.flatMap { $0.indices.contains(idx) ? $0[idx] : $0.last }
                let suggested = overloadSuggestion(for: planned.exerciseID, targetReps: planned.reps)
                return SetLog(reps: planned.reps,
                              weight: suggested ?? prev?.weight ?? planned.weight,
                              seconds: planned.seconds)
            }
            return ExerciseLog(exerciseID: planned.exerciseID, sets: sets, restSeconds: planned.restSeconds)
        }
        if lighter { logs = Self.lightened(logs, increment: data.weightIncrement) }
        let name = template?.name ?? "Entreno libre"
        activeSession = WorkoutSession(templateID: template?.id, name: lighter ? name + WorkoutSession.lightSuffix : name,
                                       start: Date(), exercises: logs)
    }

    func finishWorkout() {
        guard var s = activeSession else { return }
        s.end = Date()
        // Quita series sin completar y ejercicios vacíos.
        s.exercises = s.exercises.compactMap { log in
            var l = log
            l.sets = l.sets.filter(\.done)
            return l.sets.isEmpty ? nil : l
        }
        if !s.exercises.isEmpty {
            if data.healthLinked && data.saveWorkoutsToHealth { s.savedToHealth = false }
            let records = recordHits(in: s)
            data.sessions.append(s)
            if s.savedToHealth == false { Task { await syncWorkoutsToHealth() } }
            lastWorkoutRecords = records
            lastWorkoutRecordsSession = s.id
            let extra = records.isEmpty ? "" : (records.count == 1 ? " · 1 récord nuevo" : " · \(records.count) récords nuevos")
            show("Entreno guardado · \(s.completedSets) series · \(Int(s.volume)) kg" + extra, icon: "trophy.fill")
        }
        workoutRestEnd = nil
        NotificationService.cancelRest()
        activeSession = nil
    }

    func discardWorkout() {
        workoutRestEnd = nil
        NotificationService.cancelRest()
        activeSession = nil
    }

    func delete(_ session: WorkoutSession) {
        undoable("Entreno eliminado") {
            data.sessions.removeAll { $0.id == session.id }
        }
    }

    /// Repite la última sesión registrada como plantilla improvisada.
    func repeatLastWorkout(lighter: Bool = false) {
        guard activeSession == nil, let last = data.sessions.max(by: { $0.start < $1.start }) else { return }
        var logs = last.exercises.map { log in
            ExerciseLog(exerciseID: log.exerciseID,
                        sets: log.sets.map { SetLog(reps: $0.reps, weight: $0.weight, seconds: $0.seconds, isWarmup: $0.isWarmup) },
                        restSeconds: log.restSeconds)
        }
        if lighter { logs = Self.lightened(logs, increment: data.weightIncrement) }
        let base = last.isLight ? String(last.name.dropLast(WorkoutSession.lightSuffix.count)) : last.name
        activeSession = WorkoutSession(templateID: last.templateID, name: lighter ? base + WorkoutSession.lightSuffix : base,
                                       start: Date(), exercises: logs)
    }

    /// Sugerencia de progresión: si en la última sesión se completaron todas las series
    /// de trabajo con las repeticiones objetivo, toca subir el peso.
    func overloadSuggestion(for exerciseID: String, targetReps: Int) -> Double? {
        guard let log = lastLog(for: exerciseID) else { return nil }
        let work = log.sets.filter { !$0.isWarmup && $0.done }
        guard !work.isEmpty, let top = work.map(\.weight).max(), top > 0,
              work.allSatisfy({ $0.reps >= targetReps }) else { return nil }
        return top + data.weightIncrement
    }

    /// Volumen total (kg) por semana, últimas `weeks` semanas.
    func weeklyVolume(weeks: Int = 8) -> [WeekVolume] {
        let start = Date().startOfWeek
        return (0..<weeks).reversed().map { i in
            let w = start.adding(days: -7 * i)
            let v = data.sessions.filter { $0.start >= w && $0.start < w.adding(days: 7) }.reduce(0) { $0 + $1.volume }
            return WeekVolume(week: w, volume: v)
        }
    }

    /// Mejor marca (1RM estimado, fórmula de Epley) por ejercicio.
    func personalRecords() -> [PersonalRecord] {
        var best: [String: (Double, Double, Int, Date)] = [:]
        for s in data.sessions {
            for log in s.exercises {
                for set in log.sets where set.done && !set.isWarmup && set.weight > 0 && set.reps > 0 {
                    let e1rm = Self.oneRM(weight: set.weight, reps: set.reps)
                    if e1rm > (best[log.exerciseID]?.0 ?? 0) {
                        best[log.exerciseID] = (e1rm, set.weight, set.reps, s.start)
                    }
                }
            }
        }
        var result: [PersonalRecord] = []
        for (id, v) in best {
            if let ex = exercise(id) {
                result.append(PersonalRecord(exercise: ex, oneRM: v.0, weight: v.1, reps: v.2, date: v.3))
            }
        }
        return result.sorted { $0.oneRM > $1.oneRM }
    }

    func workoutsThisWeek() -> Int {
        let start = Date().startOfWeek
        return data.sessions.filter { $0.start >= start }.count
    }

    func workoutStreakWeeks() -> Int {
        var weeks = 0
        var start = Date().startOfWeek
        if !data.sessions.contains(where: { $0.start >= start }) { start = start.adding(days: -7) }
        while data.sessions.contains(where: { $0.start >= start && $0.start < start.adding(days: 7) }) {
            weeks += 1
            start = start.adding(days: -7)
        }
        return weeks
    }

    func addWeight(_ kg: Double, date: Date = Date()) {
        data.bodyWeights.removeAll { $0.date.isSameDay(date) }
        data.bodyWeights.append(BodyWeightEntry(date: date, kg: kg))
        data.bodyWeights.sort { $0.date < $1.date }
    }

    // MARK: Resumen del día (pantalla Inicio)

    struct DaySummary {
        var habitsDone: Int
        var habitsTotal: Int
        var tasksDone: Int
        var tasksTotal: Int
        var water: Int
        var focus: Int
        var progress: Double
        var remaining: Int
        /// Cosas del día hechas y totales (hábitos, tareas, entrenos y rutinas).
        var done = 0
        var total = 0
    }

    func summary(for date: Date = Date()) -> DaySummary {
        let due = data.habits.filter { isHabitDue($0, on: date) }
        let habitsDone = due.filter { habitValue($0, on: date) >= $0.target }.count
        let todays = data.reminders.filter { r in
            if let d = r.dueDate { return d.isSameDay(date) }
            return r.bucket == .today && date.isSameDay(Date())
        }
        let tasksDone = todays.filter(\.isDone).count
        let workouts = data.templates.filter { $0.weekdays.contains(date.weekday) }
        let workoutsDone = workouts.filter { t in data.sessions.contains { $0.templateID == t.id && $0.start.isSameDay(date) } }.count
        let routines = data.routines.filter { $0.isActive && $0.weekdays.contains(date.weekday) }
        let routinesDone = routines.filter { routineProgress($0, on: date) >= 1 }.count
        let total = due.count + todays.count + workouts.count + routines.count
        let done = habitsDone + tasksDone + workoutsDone + routinesDone
        let d = day(date)
        return DaySummary(habitsDone: habitsDone, habitsTotal: due.count,
                          tasksDone: tasksDone, tasksTotal: todays.count,
                          water: d.water, focus: d.focusMinutes,
                          progress: total == 0 ? 0 : Double(done) / Double(total),
                          remaining: total - done, done: done, total: total)
    }
}

struct WeekVolume: Identifiable {
    var week: Date
    var volume: Double
    var id: Date { week }
}

struct PersonalRecord: Identifiable {
    var exercise: Exercise
    var oneRM: Double
    var weight: Double
    var reps: Int
    var date: Date
    var id: String { exercise.id }
}

struct AgendaItem: Identifiable, Hashable {
    enum Kind { case event, workout, routine, reminder }
    var id: UUID
    var title: String
    var time: Date?
    var end: Date?
    var kind: Kind
    var colorIndex: Int
    var done = false

    var icon: String {
        switch kind {
        case .event: "calendar"
        case .workout: "dumbbell.fill"
        case .routine: "repeat"
        case .reminder: "bell.fill"
        }
    }
}

// MARK: - Actividad en directo

extension AppStore {
    /// Nombre del siguiente ejercicio con series pendientes.
    var nextExerciseName: String? {
        activeSession?.exercises.first { $0.sets.contains { !$0.done } }.flatMap { exercise($0.exerciseID)?.name }
    }

    func setWorkoutRest(_ end: Date?) {
        workoutRestEnd = end
        updateWorkoutActivity()
    }

    func updateWorkoutActivity() {
        #if canImport(ActivityKit) && os(iOS)
        guard storage == .documents else { return }
        LiveActivities.show(.workout, activeSession.map {
            LiveActivities.workoutState($0, restEnd: workoutRestEnd, nextExercise: nextExerciseName)
        })
        #endif
    }

    func updateDetoxActivity() {
        #if canImport(ActivityKit) && os(iOS)
        guard storage == .documents else { return }
        LiveActivities.show(.detox, activeDetox.map(LiveActivities.detoxState))
        #endif
    }
}
