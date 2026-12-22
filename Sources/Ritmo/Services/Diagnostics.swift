import Foundation
import UIKit

// MARK: - Diagnóstico
//
// Batería de comprobaciones de la lógica de Ritmo. La usan:
//   • Ajustes → Diagnóstico, para probarla en tu propio iPhone;
//   • los tests automáticos (RitmoTests/LogicTests), en cada subida a GitHub.
// Cada prueba trabaja sobre un almacén en memoria (`AppStore(storage: .memory)`)
// con los avisos silenciados: nunca toca tus datos ni tus notificaciones.

struct DiagnosticCheck: Identifiable, Hashable {
    enum Level: String { case pass, fail, info, warning }

    let id = UUID()
    let section: String
    let name: String
    let level: Level
    let detail: String

    var passed: Bool { level != .fail }
}

@MainActor
final class DiagnosticRecorder {
    private(set) var checks: [DiagnosticCheck] = []
    var section = ""

    func expect(_ condition: Bool, _ name: String, _ detail: @autoclosure () -> String = "") {
        checks.append(DiagnosticCheck(section: section, name: name,
                                      level: condition ? .pass : .fail,
                                      detail: condition ? "" : detail()))
    }

    func equal<T: Equatable>(_ value: T, _ expected: T, _ name: String) {
        expect(value == expected, name, "Esperado \(Self.text(expected)), se obtuvo \(Self.text(value))")
    }

    func info(_ name: String, _ detail: String, warning: Bool = false) {
        checks.append(DiagnosticCheck(section: section, name: name, level: warning ? .warning : .info, detail: detail))
    }

    private static func text<T>(_ value: T) -> String {
        let s = String(describing: value)
        if s.hasPrefix("Optional("), s.hasSuffix(")") { return String(s.dropFirst(9).dropLast()) }
        return s == "nil" ? "nada" : s
    }
}

@MainActor
enum Diagnostics {
    static let logicSections = ["Calendario", "Recordatorios", "Añadir rápido", "Hábitos", "Rutinas",
                                "Retos", "Entreno", "Ejercicios propios", "Salud", "DetoxM", "Widgets", "Semana", "Datos", "Sincronización",
                                "Cuenta", "En directo", "iPhone"]

    /// Cuánto tardó cada sección en la última ejecución (para saber qué es lento).
    static var lastSuiteTimes: [(String, TimeInterval)] = []

    /// Las secciones más lentas de la última ejecución, en texto.
    static var slowestSuites: String {
        lastSuiteTimes.sorted { $0.1 > $1.1 }.prefix(4)
            .map { "\($0.0) \(String(format: "%.2f s", $0.1))" }.joined(separator: ", ")
    }

    /// Ejecuta todas las pruebas de lógica. Es rápido (milisegundos) y no tiene efectos.
    /// Es asíncrono porque las pruebas de sincronización recorren `syncNow` con una red simulada.
    static func runLogic() async -> [DiagnosticCheck] {
        let wasMuted = NotificationService.isMuted
        NotificationService.isMuted = true
        defer { NotificationService.isMuted = wasMuted }

        let r = DiagnosticRecorder()
        var times: [(String, TimeInterval)] = []
        defer { lastSuiteTimes = times }
        let suites: [(String, (DiagnosticRecorder) -> Void)] = [
            ("Calendario", calendar), ("Recordatorios", reminders), ("Añadir rápido", quickAdd),
            ("Hábitos", habits), ("Rutinas", routines), ("Retos", challenges), ("Entreno", workouts),
            ("Ejercicios propios", customExercises),
            ("Salud", health), ("DetoxM", detox), ("Widgets", widgets), ("Semana", weekly), ("Datos", dataChecks), ("Cuenta", account),
            ("En directo", liveActivities), ("iPhone", deviceSync),
        ]
        for (name, suite) in suites {
            r.section = name
            let start = Date()
            suite(r)
            times.append((name, Date().timeIntervalSince(start)))
        }
        let asyncSuites: [(String, (DiagnosticRecorder) async -> Void)] = [
            ("Sincronización", syncChecks),
        ]
        for (name, suite) in asyncSuites {
            r.section = name
            let start = Date()
            await suite(r)
            times.append((name, Date().timeIntervalSince(start)))
        }
        return r.checks
    }

    /// Estado del iPhone: permisos, datos guardados y versión. Solo informa.
    static func systemStatus(store: AppStore) async -> [DiagnosticCheck] {
        let r = DiagnosticRecorder()
        r.section = "Este iPhone"

        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        r.info("Versión de Life OS", "\(version) (\(build)) · iOS \(UIDevice.current.systemVersion)")

        if let url = store.dataFileURL {
            let recent: (Date) -> Bool = { Date().timeIntervalSince($0) < DataRecords.shownFor }
            if let incident = store.dataIncident, recent(incident.date) {
                r.info("Datos guardados", DataTexts.incidentStatus(incident), warning: true)
            } else if let report = store.dropReport, recent(report.date) {
                r.info("Datos guardados", DataTexts.dropStatus(report), warning: true)
            } else if let raw = try? Data(contentsOf: url) {
                let ok = (try? JSONDecoder().decode(AppData.self, from: raw)) != nil
                let kb = ByteCountFormatter.string(fromByteCount: Int64(raw.count), countStyle: .file)
                r.info("Datos guardados", ok ? "Se leen bien · \(kb)" : "El archivo no se puede leer", warning: !ok)
            } else {
                r.info("Datos guardados", "Aún no hay archivo (se crea al hacer el primer cambio)")
            }
            let probe = url.deletingLastPathComponent().appendingPathComponent(".ritmo-probe")
            let writable = (try? Data("ok".utf8).write(to: probe)) != nil
            try? FileManager.default.removeItem(at: probe)
            r.info("Se puede guardar", writable ? "Sí" : "No: el almacenamiento no acepta cambios", warning: !writable)
        } else {
            r.info("Datos guardados", "Modo de prueba: los datos están solo en memoria")
        }
        if let pause = store.syncState.paused {
            r.info("Sincronización", DataTexts.pauseStatus(pause, localApp: AppStore.appVersion), warning: true)
        }
        if let conflict = store.syncState.conflict {
            r.info("Sincronización", DataTexts.conflictStatus(conflict), warning: true)
        } else if let outcome = store.syncEnvironment?.ledger.conflictOutcome,
                  outcome.date > Date().addingTimeInterval(-30 * 24 * 3600) {
            r.info("Sincronización", DataTexts.conflictOutcomeStatus(outcome))
        }
        let d = store.data
        r.info("Contenido", "\(d.events.count) eventos · \(d.reminders.count) recordatorios · \(d.habits.count) hábitos · "
               + "\(d.routines.count) rutinas · \(d.templates.count) plantillas · \(d.sessions.count) entrenos")

        let (auth, pending) = await NotificationService.status()
        switch auth {
        case .authorized, .provisional, .ephemeral:
            r.info("Notificaciones", "Permitidas · \(pending) avisos programados")
        case .denied:
            r.info("Notificaciones", "Desactivadas: actívalas en Ajustes del iPhone → Life OS", warning: true)
        default:
            r.info("Notificaciones", "Aún no has dado permiso (se pide al crear el primer aviso)", warning: true)
        }

        if !HealthService.isAvailable {
            r.info("Salud", "Este dispositivo no tiene la app Salud", warning: true)
        } else if let h = d.health {
            let src = h.source == HealthSnapshot.demoSource ? "datos de ejemplo" : "app Salud"
            r.info("Salud", "\(d.healthLinked ? "Conectada" : "Sin conectar") · \(h.days.count) días de \(src) · "
                   + "actualizado \(h.updated.formatted("dMMMHHmm"))", warning: !d.healthLinked)
        } else {
            r.info("Salud", d.healthLinked ? "Conectada, pero sin datos todavía" : "Sin conectar (pestaña Salud → Conectar)",
                   warning: true)
        }
        let group = WidgetShared.directory != nil
        r.info("Widgets", group ? "Conectados (App Group \(WidgetShared.groupID))"
               : "Sin App Group: los widgets muestran un ejemplo. Reinstala la .ipa con Sideloadly",
               warning: !group)
        if let folder = UserDefaults.standard.string(forKey: Backup.Key.folderName) {
            let last = UserDefaults.standard.double(forKey: Backup.Key.lastFolderBackup)
            let error = UserDefaults.standard.string(forKey: Backup.Key.lastError)
            r.info("Copias de seguridad", error ?? "En «\(folder)» · "
                   + (last > 0 ? "última \(Date(timeIntervalSince1970: last).formatted("dMMMHHmm"))" : "aún no hay ninguna"),
                   warning: error != nil)
        } else {
            let local = store.localBackupDirectory.map { Backup.datedBackups(in: $0).count } ?? 0
            r.info("Copias de seguridad", "Solo en este iPhone (\(local) copias). Elige una carpeta de iCloud Drive en Ajustes",
                   warning: true)
        }
        r.info("Tiempo de uso", d.screenTimeLinked ? "Conectado" : "Sin conectar: DetoxM usa tus sesiones y datos de ejemplo")
        return r.checks
    }

    // MARK: Utilidades

    private static func fresh() -> AppStore { AppStore(storage: .memory) }

    private static var today: Date { Date().startOfDay }

    private static func at(_ hour: Int, _ minute: Int = 0, _ day: Date = Date()) -> Date {
        Calendar.app.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
    }

    // MARK: Widgets

    private static func widgets(_ r: DiagnosticRecorder) {
        let s = fresh()
        s.loadDemo()
        let snap = s.widgetSnapshot()
        let summary = s.summary()
        r.equal(snap.habitsTotal, summary.habitsTotal, "El widget cuenta los mismos hábitos que Inicio")
        r.equal(snap.remaining, summary.remaining, "El widget muestra las mismas cosas pendientes que Inicio")
        r.expect(abs(snap.progress - summary.progress) < 0.001, "El anillo del widget coincide con el de Inicio",
                 "Widget \(snap.progress) · Inicio \(summary.progress)")
        r.equal(snap.habits.count, s.data.habits.filter { s.isHabitDue($0, on: Date()) }.count,
                "El widget de hábitos lista solo los que tocan hoy")
        r.expect(zip(snap.agenda, snap.agenda.dropFirst()).allSatisfy { ($0.time ?? .distantPast) <= ($1.time ?? .distantFuture) },
                 "La agenda del widget va en orden de hora")

        let decoded = WidgetShared.encode(snap).flatMap { WidgetShared.decode(WidgetSnapshot.self, from: $0) }
        r.expect(decoded == snap, "El resumen se guarda y se lee sin perder nada")

        let sleeper = fresh()
        r.expect(sleeper.widgetSnapshot().sleep == nil, "Sin datos de Salud el widget de sueño no inventa nada")
        sleeper.loadDemoHealth()
        let night = sleeper.widgetSnapshot().sleep
        r.expect(night.map { $0.minutes > 0 && $0.score != nil && $0.readiness != nil } == true,
                 "El widget de sueño recibe la última noche, su puntuación y la preparación")
        let withSleep = sleeper.widgetSnapshot()
        r.expect(WidgetShared.encode(withSleep).flatMap { WidgetShared.decode(WidgetSnapshot.self, from: $0) } == withSleep,
                 "El sueño se guarda y se lee en el resumen de los widgets")
        if var raw = WidgetShared.encode(snap).flatMap({ try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }) {
            raw["sleep"] = nil
            let old = (try? JSONSerialization.data(withJSONObject: raw)).flatMap { WidgetShared.decode(WidgetSnapshot.self, from: $0) }
            r.expect(old != nil, "Los widgets leen resúmenes de versiones anteriores sin sueño")
        }

        let tomorrow = Date().adding(days: 1)
        let moved = snap.adjusted(to: tomorrow)
        r.expect(moved.habits.allSatisfy { $0.value == 0 } && moved.doneCount == 0,
                 "A medianoche el widget empieza el día a cero aunque no abras la app")
        r.expect(moved.agenda.allSatisfy { $0.time.map { $0.isSameDay(tomorrow) } ?? false },
                 "Al cambiar de día el widget muestra la agenda de ese día")

        let base = WidgetSnapshot.sample()
        let pending = base.habits.firstIndex { !$0.isDone && $0.target == 1 }!
        let on = WidgetShared.toggled(base, habitAt: pending)
        r.expect(on.habits[pending].isDone && on.habitsDone == base.habitsDone + 1 && on.doneCount == base.doneCount + 1,
                 "Marcar un hábito en el widget lo completa y suma al progreso")
        let off = WidgetShared.toggled(on, habitAt: pending)
        r.expect(off == base, "Tocarlo otra vez lo desmarca y todo queda como estaba")
        let counter = base.habits.firstIndex { $0.target > 1 && !$0.isDone }!
        r.equal(WidgetShared.toggled(base, habitAt: counter).habits[counter].value, base.habits[counter].value + 1,
                "En un contador, cada toque del widget suma uno")

        let habit = s.data.habits[0]
        let key = WidgetSnapshot.key(Date())
        let action = WidgetPendingAction(habitID: habit.id.uuidString, dayKey: key, value: 1)
        s.applyWidgetActions([action])
        r.equal(s.habitValue(s.data.habits[0], on: Date()), 1, "Lo marcado en el widget llega a la app al abrirla")
        s.applyWidgetActions([action])
        r.equal(s.habitValue(s.data.habits[0], on: Date()), 1, "Aplicar la misma acción dos veces no la duplica")
        r.equal(s.applyWidgetActions([WidgetPendingAction(habitID: UUID().uuidString, dayKey: key, value: 1)]), 0,
                "Una acción de un hábito borrado se ignora")

        let provision = Data(("garbage<?xml version=\"1.0\"?><plist version=\"1.0\"><dict><key>Entitlements</key><dict>"
            + "<key>com.apple.security.application-groups</key><array><string>group.ABC.com.ritmo.planner</string></array>"
            + "</dict></dict></plist>more").utf8)
        r.equal(WidgetShared.groupID(fromProvision: provision), "group.ABC.com.ritmo.planner",
                "Encuentra el App Group aunque Sideloadly le cambie el nombre")

        s.publishWidgets()
        r.expect(s.lastWidgetSnapshot == nil, "Las pruebas nunca tocan los widgets reales")

        let next = snap.next(after: Date())
        r.expect(next == nil || (next!.time ?? .distantPast) > Date(), "«Siguiente» en el widget siempre es algo futuro")
    }

    // MARK: Calendario

    private static func calendar(_ r: DiagnosticRecorder) {
        let s = fresh()
        var ev = CalendarEvent(title: "Prueba", start: at(12), end: at(13))
        s.upsert(ev)
        r.expect(s.events(on: today).contains { $0.id == ev.id }, "Un evento nuevo aparece en su día")
        r.expect(!s.events(on: today.adding(days: 1)).contains { $0.id == ev.id }, "…y no aparece al día siguiente")
        r.expect(s.agenda(on: today).contains { $0.id == ev.id && $0.kind == .event }, "El evento sale en la agenda del día")
        r.expect(s.hasActivity(on: today), "El día queda marcado con actividad en el calendario")

        ev.title = "Prueba editada"
        s.upsert(ev)
        r.equal(s.data.events.filter { $0.id == ev.id }.count, 1, "Editar un evento no lo duplica")
        r.equal(s.data.events.first { $0.id == ev.id }?.title, "Prueba editada", "Editar un evento guarda el cambio")

        let night = CalendarEvent(title: "Noche", start: at(23), end: at(23).addingTimeInterval(3 * 3600))
        s.upsert(night)
        r.expect(s.events(on: today).contains { $0.id == night.id }
                 && s.events(on: today.adding(days: 1)).contains { $0.id == night.id },
                 "Un evento que cruza la medianoche aparece en los dos días")

        let birthday = CalendarEvent(title: "Cumple", start: today.adding(days: 3), end: today.adding(days: 4), allDay: true)
        s.upsert(birthday)
        r.expect(s.events(on: today.adding(days: 3)).contains { $0.id == birthday.id }
                 && !s.events(on: today.adding(days: 4)).contains { $0.id == birthday.id },
                 "Un evento de todo el día ocupa solo su día")
        r.expect(s.agenda(on: today.adding(days: 3)).first { $0.id == birthday.id }?.time == nil,
                 "Un evento de todo el día no tiene hora en la agenda")

        let sorted = s.agenda(on: today).compactMap(\.time)
        r.expect(sorted == sorted.sorted(), "La agenda está ordenada por hora")

        s.delete(night)
        r.expect(!s.data.events.contains { $0.id == night.id }, "Borrar un evento lo quita")
        s.performUndo()
        r.expect(s.data.events.contains { $0.id == night.id }, "«Deshacer» recupera el evento borrado")

        let s2 = fresh()
        let soon = CalendarEvent(title: "Pronto", start: Date().addingTimeInterval(1800), end: Date().addingTimeInterval(5400))
        let later = CalendarEvent(title: "Después", start: Date().addingTimeInterval(7200), end: Date().addingTimeInterval(9000))
        let past = CalendarEvent(title: "Pasado", start: Date().addingTimeInterval(-7200), end: Date().addingTimeInterval(-3600))
        for e in [later, past, soon] { s2.upsert(e) }
        r.equal(s2.nextUp()?.id, soon.id, "«A continuación» muestra el próximo evento, no uno pasado")
    }

    // MARK: Recordatorios

    private static func reminders(_ r: DiagnosticRecorder) {
        let s = fresh()
        s.addReminder("   ")
        r.equal(s.data.reminders.count, 0, "Un recordatorio vacío no se guarda")

        s.addReminder("Comprar pan")
        guard let pan = s.data.reminders.first else { return r.expect(false, "Se puede crear un recordatorio") }
        r.equal(pan.bucket, ReminderBucket.inbox, "Un recordatorio nuevo va a la bandeja")

        s.addReminder("Llamar", bucket: .tomorrow)
        r.expect(s.data.reminders.first?.dueDate?.isSameDay(Date().adding(days: 1)) == true,
                 "Guardarlo en «Mañana» le pone la fecha de mañana")

        func get(_ id: UUID) -> ReminderItem? { s.data.reminders.first { $0.id == id } }

        s.toggle(pan)
        r.expect(get(pan.id)?.isDone == true && get(pan.id)?.completedAt != nil,
                 "Completar un recordatorio lo marca y guarda cuándo")
        s.toggle(get(pan.id)!)
        r.expect(get(pan.id)?.isDone == false && get(pan.id)?.completedAt == nil, "Volver a tocarlo lo desmarca")

        let alarm = ReminderItem(title: "Con alarma", bucket: .scheduled, dueDate: Date().adding(days: 2), hasAlarm: true)
        s.upsert(alarm)
        s.move(alarm, to: .inbox)
        let moved = get(alarm.id)
        r.expect(moved?.bucket == .inbox && moved?.dueDate == nil && moved?.hasAlarm == false,
                 "Moverlo a la bandeja le quita la fecha y la alarma")

        s.move(moved!, to: .scheduled)
        r.expect(get(alarm.id)?.dueDate != nil, "Moverlo a «Programado» le pone fecha")

        s.postpone(get(alarm.id)!)
        r.expect(get(alarm.id)?.dueDate.map { $0 > Date() } == true, "Aplazar lo lleva a una fecha futura")

        let simple = ReminderItem(title: "Sin hora", bucket: .today)
        s.upsert(simple)
        s.postpone(simple)
        r.expect(get(simple.id)?.bucket == .tomorrow && get(simple.id)?.dueDate == Date().adding(days: 1).startOfDay,
                 "Aplazar uno sin hora lo pasa a «Mañana»")

        let carried = ReminderItem(title: "De ayer", bucket: .tomorrow, dueDate: today)
        s.upsert(carried)
        s.rollOverReminders()
        r.equal(get(carried.id)?.bucket, ReminderBucket.today, "Al cambiar de día, lo de «Mañana» pasa a «Hoy»")

        let dated = ReminderItem(title: "Para hoy a las 18", bucket: .today, dueDate: at(18), hasAlarm: true)
        s.upsert(dated)
        r.expect(s.agenda(on: today).contains { $0.id == dated.id && $0.time != nil },
                 "Un recordatorio con hora aparece en la agenda")
        r.expect(s.summary().tasksTotal >= 2, "Los recordatorios de hoy cuentan en el resumen del día")

        s.delete(dated)
        r.expect(get(dated.id) == nil, "Borrar un recordatorio lo quita")
        s.performUndo()
        r.expect(get(dated.id) != nil, "«Deshacer» recupera el recordatorio borrado")
    }

    // MARK: Añadir rápido (frases en español)

    private static func quickAdd(_ r: DiagnosticRecorder) {
        let cal = Calendar.app
        let dentist = SmartParser.parse("Dentista mañana a las 17:30")
        r.expect(dentist.kind == .event && dentist.title == "Dentista" && dentist.hasTime
                 && dentist.date?.isSameDay(Date().adding(days: 1)) == true
                 && dentist.date.map { cal.component(.hour, from: $0) == 17 && cal.component(.minute, from: $0) == 30 } == true,
                 "«Dentista mañana a las 17:30» → evento mañana a las 17:30",
                 "Se obtuvo: \(dentist.kind) «\(dentist.title)» \(dentist.summary)")

        let mum = SmartParser.parse("Recuérdame llamar a mamá el viernes")
        r.expect(mum.kind == .reminder && mum.title == "Llamar a mamá" && mum.date.map { $0.weekday == 6 } == true,
                 "«Recuérdame llamar a mamá el viernes» → recordatorio el viernes",
                 "Se obtuvo: \(mum.kind) «\(mum.title)» \(mum.summary)")

        let dinner = SmartParser.parse("Cena con Ana el 24 a las 21 2h")
        r.expect(dinner.kind == .event && dinner.durationMinutes == 120
                 && dinner.date.map { cal.component(.day, from: $0) == 24 && cal.component(.hour, from: $0) == 21 } == true,
                 "«Cena con Ana el 24 a las 21 2h» → evento el día 24 de 21:00 a 23:00",
                 "Se obtuvo: «\(dinner.title)» \(dinner.summary)")

        let gym = SmartParser.parse("Gimnasio el lunes a las 7pm 90 min")
        r.expect(gym.date.map { $0.weekday == 2 && cal.component(.hour, from: $0) == 19 } == true && gym.durationMinutes == 90,
                 "«Gimnasio el lunes a las 7pm 90 min» → lunes 19:00, 90 min",
                 "Se obtuvo: \(gym.summary)")

        let bread = SmartParser.parse("Comprar pan")
        r.expect(bread.kind == .reminder && bread.date == nil && bread.title == "Comprar pan",
                 "«Comprar pan» → recordatorio sin fecha")

        let bank = SmartParser.parse("Llamar al banco !")
        r.expect(bank.priority && bank.title == "Llamar al banco", "Una «!» lo marca como importante")

        let s = fresh()
        s.capture(dentist, as: .event)
        let ev = s.data.events.first
        r.expect(ev?.title == "Dentista" && ev?.start == dentist.date
                 && ev.map { $0.end.timeIntervalSince($0.start) == 3600 } == true,
                 "Guardar «Dentista…» crea el evento con 1 h de duración")

        s.capture(bread, as: .reminder)
        r.equal(s.data.reminders.first { $0.title == "Comprar pan" }?.bucket, ReminderBucket.inbox,
                "Guardar «Comprar pan» lo deja en la bandeja")

        s.capture(mum, as: .reminder)
        r.expect(s.data.reminders.first { $0.title == "Llamar a mamá" }?.dueDate == mum.date,
                 "Guardar «Recuérdame… el viernes» le pone la fecha del viernes")

        s.capture(bread, as: .event)
        r.expect(s.data.events.contains { $0.title == "Comprar pan" }, "Puedes forzar que una frase se guarde como evento")
    }

    // MARK: Hábitos

    private static func habits(_ r: DiagnosticRecorder) {
        let s = fresh()
        let read = Habit(name: "Leer")
        s.upsert(read)
        func get(_ h: Habit) -> Habit { s.data.habits.first { $0.id == h.id }! }

        s.bumpHabit(read)
        r.equal(s.habitValue(get(read), on: Date()), 1, "Marcar un hábito lo completa hoy")
        s.bumpHabit(get(read))
        r.equal(s.habitValue(get(read), on: Date()), 0, "Volver a tocarlo lo desmarca")

        let water = Habit(name: "Agua", kind: .count, target: 8)
        s.upsert(water)
        s.bumpHabit(water, by: 3)
        r.equal(s.habitValue(get(water), on: Date()), 3, "Un contador suma lo que añades")
        s.bumpHabit(get(water), by: -10)
        r.equal(s.habitValue(get(water), on: Date()), 0, "Un contador nunca baja de cero")

        var streaky = Habit(name: "Correr")
        for back in 1...3 { streaky.log[DayKey.of(today.adding(days: -back))] = 1 }
        s.upsert(streaky)
        r.equal(s.habitStreak(get(streaky)), 3, "La racha cuenta días seguidos aunque hoy aún no esté hecho")
        s.bumpHabit(get(streaky))
        r.equal(s.habitStreak(get(streaky)), 4, "Completarlo hoy suma un día a la racha")

        let yesterday = today.adding(days: -1)
        var weekly = Habit(name: "Yoga", weekdays: Set(1...7).subtracting([yesterday.weekday]))
        weekly.log[DayKey.of(today)] = 1
        weekly.log[DayKey.of(today.adding(days: -2))] = 1
        s.upsert(weekly)
        r.equal(s.habitStreak(get(weekly)), 2, "Los días que no tocan no rompen la racha")
        r.expect(!s.isHabitDue(get(weekly), on: yesterday), "Un hábito no se pide los días que no tocan")

        let summary = s.summary()
        r.expect(summary.habitsTotal == 4 && summary.habitsDone == 2,
                 "El resumen del día cuenta los hábitos hechos y los que tocan",
                 "Se obtuvo \(summary.habitsDone) de \(summary.habitsTotal)")

        // Constancia: el historial anterior a la fecha de creación también cuenta
        // (pasa con los datos de ejemplo y al restaurar una copia).
        let h = fresh()
        var old = Habit(name: "Estirar")
        old.log[DayKey.of(today.adding(days: -10))] = 1
        h.upsert(old)
        r.equal(h.habitStart(old), today.adding(days: -10), "Un hábito cuenta desde su primer registro si es anterior a su creación")
        r.equal(h.habitCompletion(on: today.adding(days: -10)), 1.0, "La constancia muestra los días registrados antes de crear el hábito")
        r.equal(h.habitCompletion(on: today.adding(days: -11)), nil, "Antes del primer registro el hábito no cuenta en la constancia")
        r.equal(h.habitCompletion(on: today.adding(days: -5)), 0.0, "Un día sin hacer el hábito cuenta como no cumplido")

        s.delete(get(water))
        r.expect(!s.data.habits.contains { $0.id == water.id }, "Borrar un hábito lo quita")
        s.performUndo()
        r.expect(s.data.habits.contains { $0.id == water.id }, "«Deshacer» recupera el hábito y su historial")
    }

    // MARK: Rutinas

    private static func routines(_ r: DiagnosticRecorder) {
        let s = fresh()
        let steps = [RoutineStep(title: "Agua"), RoutineStep(title: "Estirar"), RoutineStep(title: "Planificar")]
        var routine = DailyRoutine(name: "Mañana", time: at(7), steps: steps)
        s.upsert(routine)
        func get() -> DailyRoutine { s.data.routines.first { $0.id == routine.id }! }

        r.equal(s.routineProgress(get(), on: Date()), 0, "Una rutina empieza el día sin pasos hechos")
        s.toggleStep(steps[0], in: get())
        r.expect(abs(s.routineProgress(get(), on: Date()) - 1.0 / 3) < 0.001, "Marcar un paso de tres → 33 %")
        s.toggleStep(steps[1], in: get())
        s.toggleStep(steps[2], in: get())
        r.equal(s.routineProgress(get(), on: Date()), 1, "Marcar todos los pasos completa la rutina")
        r.expect(s.agenda(on: today).first { $0.id == routine.id }?.done == true, "La rutina completa sale hecha en la agenda")
        s.toggleStep(steps[0], in: get())
        r.expect(abs(s.routineProgress(get(), on: Date()) - 2.0 / 3) < 0.001, "Desmarcar un paso baja el progreso")
        r.equal(s.routineProgress(get(), on: today.adding(days: 1)), 0, "Cada día la rutina empieza de cero")

        let item = s.agenda(on: today).first { $0.id == routine.id }
        r.expect(item?.kind == .routine && item?.time.map { Calendar.app.component(.hour, from: $0) == 7 } == true,
                 "La rutina aparece en la agenda a su hora")

        routine = get()
        routine.isActive = false
        s.upsert(routine)
        r.expect(!s.agenda(on: today).contains { $0.id == routine.id }, "Una rutina en pausa no sale en la agenda")
    }

    // MARK: Retos

    private static func challenges(_ r: DiagnosticRecorder) {
        let s = fresh()
        let c = Challenge(length: .d7, title: "Sin azúcar", rules: ["Nada de azúcar añadido"], startDate: Date())
        s.start(c)
        r.equal(s.activeChallenge(.d7)?.id, c.id, "Un reto nuevo queda activo")
        s.toggleChallengeDay(c)
        let marked = s.data.challenges.first { $0.id == c.id }!
        r.expect(marked.completedDays.contains(DayKey.of(Date())) && abs(marked.progress - 1.0 / 7) < 0.001,
                 "Marcar hoy suma un día (1 de 7)")
        s.toggleChallengeDay(marked)
        r.expect(s.data.challenges.first { $0.id == c.id }!.completedDays.isEmpty, "Volver a tocarlo desmarca el día")
        s.abandon(c)
        r.expect(s.activeChallenge(.d7) == nil, "Abandonar un reto lo desactiva")

        let day = Challenge(length: .h24, title: "Un día perfecto", rules: [], startDate: Date())
        s.start(day)
        s.toggleChallengeDay(day)
        let done = s.data.challenges.first { $0.id == day.id }!
        r.expect(done.isFinished && !done.isActive, "Completar todos los días termina el reto")
    }

    // MARK: Entreno

    private static func workouts(_ r: DiagnosticRecorder) {
        let ids = ExerciseLibrary.all.map(\.id)
        r.equal(Set(ids).count, ids.count, "La biblioteca no tiene ejercicios repetidos")
        let missing = StarterPlans.all.flatMap(\.templates).flatMap(\.exercises)
            .map(\.exerciseID).filter { ExerciseLibrary.byID[$0] == nil }
        r.expect(missing.isEmpty, "Todos los planes de inicio usan ejercicios que existen",
                 "No existen: \(missing.joined(separator: ", "))")

        let s = fresh()
        guard let plan = StarterPlans.all.first else { return r.expect(false, "Hay planes de inicio") }
        s.install(plan)
        r.equal(s.data.templates.count, plan.templates.count, "Instalar un plan crea sus plantillas")
        guard let t = s.data.templates.first, let first = t.exercises.first else { return }

        s.startWorkout(from: t)
        let active = s.activeSession
        r.expect(active?.exercises.count == t.exercises.count
                 && zip(active?.exercises ?? [], t.exercises).allSatisfy { $0.sets.count == $1.sets },
                 "Empezar un entreno copia sus ejercicios y series")
        r.expect(active?.completedSets == 0, "Un entreno empieza sin series hechas")

        s.startWorkout(from: s.data.templates.last)
        r.equal(s.activeSession?.id, active?.id, "No se puede empezar otro entreno con uno en curso")

        for i in s.activeSession!.exercises[0].sets.indices {
            s.activeSession!.exercises[0].sets[i].weight = 50
            s.activeSession!.exercises[0].sets[i].reps = first.reps
            s.activeSession!.exercises[0].sets[i].done = true
        }
        let expectedVolume = Double(first.sets * first.reps) * 50
        r.equal(s.activeSession?.volume, expectedVolume, "El volumen en curso es series × reps × kg")
        s.finishWorkout()
        r.expect(s.activeSession == nil, "Terminar cierra el entreno en curso")
        r.equal(s.data.sessions.count, 1, "Terminar guarda el entreno en el historial")
        let saved = s.data.sessions.first
        r.equal(saved?.exercises.count, 1, "Solo se guardan los ejercicios con series hechas")
        r.equal(saved?.volume, expectedVolume, "El volumen guardado es correcto")
        r.expect(saved?.end != nil, "El entreno guardado tiene hora de fin")
        r.equal(s.workoutsThisWeek(), 1, "Cuenta como entreno de esta semana")
        r.expect(s.workoutStreakWeeks() >= 1, "Mantiene la racha semanal")

        let increment = s.data.weightIncrement
        r.equal(s.overloadSuggestion(for: first.exerciseID, targetReps: first.reps), 50 + increment,
                "Si completas todas las reps, propone subir \(increment.clean) kg")
        r.equal(s.overloadSuggestion(for: first.exerciseID, targetReps: first.reps + 5), nil,
                "Si no llegas a las reps objetivo, no propone subir")

        s.startWorkout(from: t)
        r.equal(s.activeSession?.exercises.first?.sets.first?.weight, 50 + increment,
                "El siguiente entreno ya trae el peso propuesto")
        s.discardWorkout()
        r.expect(s.activeSession == nil && s.data.sessions.count == 1, "Descartar no guarda nada")

        s.startWorkout(from: t)
        s.finishWorkout()
        r.equal(s.data.sessions.count, 1, "Un entreno sin series hechas no se guarda")

        r.expect(s.isPR(exerciseID: first.exerciseID, set: SetLog(reps: first.reps, weight: 80, done: true)),
                 "Levantar más que nunca cuenta como récord")
        r.expect(!s.isPR(exerciseID: first.exerciseID, set: SetLog(reps: first.reps, weight: 20, done: true)),
                 "Levantar menos no es récord")
        let pr = s.personalRecords().first { $0.exercise.id == first.exerciseID }
        r.expect(pr.map { abs($0.oneRM - 50 * (1 + Double(first.reps) / 30)) < 0.01 } == true,
                 "El 1RM estimado usa la fórmula de Epley")
        records(r)

        s.repeatLastWorkout()
        r.expect(s.activeSession?.exercises.count == 1 && s.activeSession?.completedSets == 0,
                 "Repetir el último entreno copia sus series sin completar")
        s.discardWorkout()

        s.startWorkout(from: nil)
        r.expect(s.activeSession?.name == "Entreno libre" && s.activeSession?.exercises.isEmpty == true,
                 "Se puede empezar un entreno libre vacío")
        s.discardWorkout()

        let todayTemplate = WorkoutTemplate(name: "Hoy toca", exercises: t.exercises, weekdays: [Date().weekday])
        s.upsert(todayTemplate)
        r.expect(s.agenda(on: today).contains { $0.id == todayTemplate.id && $0.kind == .workout },
                 "Un entreno programado para hoy sale en la agenda")

        s.addWeight(80)
        s.addWeight(79.5)
        r.expect(s.data.bodyWeights.count == 1 && s.data.bodyWeights.last?.kg == 79.5,
                 "Registrar el peso dos veces el mismo día guarda solo el último")
    }

    // MARK: Salud

    // MARK: Ejercicios propios

    private static func customExercises(_ r: DiagnosticRecorder) {
        let s = fresh()
        let base = s.exercises.count
        func draft(_ name: String, _ part: BodyPart = .upperLegs, mode: TrackingMode = .reps) -> Exercise {
            Exercise(id: "", name: name, bodyPart: part, equipment: .machine, target: "", mode: mode)
        }

        r.equal(s.customExerciseProblem(name: "   "), .emptyName, "Un ejercicio sin nombre no se guarda")
        r.expect(s.saveCustomExercise(draft("  ")) == nil && s.data.customExercises.isEmpty,
                 "Guardar sin nombre no crea nada")
        r.equal(s.customExerciseProblem(name: "press de BANCA"), .duplicateName("Press de banca"),
                "No se puede repetir el nombre de un ejercicio de la biblioteca")

        let hip = s.saveCustomExercise(Exercise(
            id: "", name: "  Hip   thrust en máquina ", bodyPart: .upperLegs, equipment: .machine, target: " ",
            secondary: [" Isquios ", ""], instructions: ["Apoya la espalda.", "  ", "Empuja con la cadera."]))
        r.expect(hip != nil && hip!.id.hasPrefix("custom-") && hip!.isCustom, "Se crea un ejercicio personal")
        r.equal(hip?.name, "Hip thrust en máquina", "El nombre se limpia de espacios de más")
        r.equal(hip?.target, BodyPart.upperLegs.title, "Sin músculo principal se usa la parte del cuerpo")
        r.equal(hip?.secondary, ["Isquios"], "Los músculos secundarios vacíos se descartan")
        r.equal(hip?.instructions.count, 2, "Los pasos vacíos se descartan")
        r.equal(s.customExerciseProblem(name: "HIP THRUST EN MAQUINA"), .duplicateName("Hip thrust en máquina"),
                "Tampoco se repiten nombres propios, aunque cambien mayúsculas o tildes")
        r.expect(s.saveCustomExercise(draft("hip thrust en maquina")) == nil, "Guardar un nombre repetido no crea nada")

        // Sin límite: cada usuario crea tantos como quiera.
        for n in 1...60 { s.saveCustomExercise(draft("Variante \(n)", .upperArms)) }
        r.equal(s.data.customExercises.count, 61, "Se pueden crear muchos ejercicios propios")
        r.equal(Set(s.data.customExercises.map(\.id)).count, 61, "Cada ejercicio propio tiene su propio identificador")
        r.equal(s.exercises.count, base + 61, "Los ejercicios propios aparecen junto a los de la biblioteca")
        guard let hip else { return }
        r.expect(s.exercise(hip.id)?.name == hip.name, "Un ejercicio propio se encuentra por su identificador")

        r.expect(s.searchExercises("thrust maquina").map(\.id) == [hip.id], "La búsqueda ignora tildes y orden de palabras")
        r.expect(s.searchExercises("isquios").contains { $0.id == hip.id }, "La búsqueda incluye los músculos secundarios")
        let mine = s.searchExercises("", mineOnly: true)
        r.expect(mine.count == 61 && mine.allSatisfy(\.isCustom), "El filtro «Míos» muestra solo los ejercicios propios")
        r.expect(s.searchExercises("", part: .upperLegs, mineOnly: true).map(\.id) == [hip.id],
                 "El filtro «Míos» se combina con la parte del cuerpo")

        var edited = hip
        edited.name = "Elevación de cadera en máquina"
        edited.mode = .time
        r.expect(s.saveCustomExercise(edited)?.name == "Elevación de cadera en máquina" && s.data.customExercises.count == 61,
                 "Editar un ejercicio lo cambia sin duplicarlo")
        r.equal(s.customExerciseProblem(name: "Elevación de cadera en máquina", excluding: hip.id), nil,
                "Al editar, su propio nombre no cuenta como repetido")
        r.equal(s.exercise(hip.id)?.mode, .time, "Sin entrenos se puede cambiar cómo se mide")
        edited.mode = .reps
        s.saveCustomExercise(edited)

        var routine = WorkoutTemplate(name: "Pierna")
        routine.exercises = [PlannedExercise(exerciseID: hip.id), PlannedExercise(exerciseID: "back-squat")]
        s.upsert(routine)
        s.startWorkout(from: routine)
        r.equal(s.activeSession?.exercises.first?.exerciseID, hip.id, "Un ejercicio propio se puede usar en un entreno")
        s.activeSession?.exercises[0].sets[0].done = true
        s.finishWorkout()
        r.equal(s.exerciseUsage(hip.id).templates, 1, "Se cuenta en cuántas rutinas está")
        r.equal(s.exerciseUsage(hip.id).sessions, 1, "Se cuenta en cuántos entrenos está")

        edited.mode = .time
        s.saveCustomExercise(edited)
        r.equal(s.exercise(hip.id)?.mode, .reps, "Con entrenos registrados no cambia cómo se mide")
        r.expect(s.deleteExerciseWarning(hip.id).contains("1 rutina") && s.deleteExerciseWarning(hip.id).contains("historial"),
                 "El aviso de borrar explica qué pasará")

        s.deleteCustomExercise(hip.id)
        r.expect(!s.exercises.contains { $0.id == hip.id }, "Un ejercicio eliminado desaparece de las listas")
        r.expect(s.data.templates.first { $0.id == routine.id }?.exercises.map(\.exerciseID) == ["back-squat"], "Se quita de las rutinas que lo usaban")
        r.equal(s.exercise(hip.id)?.name, "Elevación de cadera en máquina", "El historial conserva el nombre de un ejercicio eliminado")
        r.equal(s.customExerciseProblem(name: "Elevación de cadera en máquina"), nil, "Su nombre queda libre para otro ejercicio")
        s.performUndo()
        r.expect(s.exercises.contains { $0.id == hip.id } && s.data.templates.first { $0.id == routine.id }?.exercises.count == 2,
                 "Deshacer recupera el ejercicio y sus rutinas")

        guard let unused = s.data.customExercises.first(where: { $0.name == "Variante 1" }) else { return }
        s.deleteCustomExercise(unused.id)
        r.expect(!s.data.customExercises.contains { $0.id == unused.id },
                 "Un ejercicio que no se ha usado se borra del todo")

        let saved = try? JSONEncoder().encode(s.data)
        let restored = saved.flatMap { try? JSONDecoder().decode(AppData.self, from: $0) }
        r.equal(restored?.customExercises.count, s.data.customExercises.count, "Los ejercicios propios se guardan y se recuperan")
        let old = Data(#"{"id":"custom-1","name":"Viejo","bodyPart":"upperLegs","equipment":"machine","target":"Piernas","secondary":[],"instructions":[],"mode":"reps","isCustom":true}"#.utf8)
        r.expect((try? JSONDecoder().decode(Exercise.self, from: old))?.isArchived == false,
                 "Los ejercicios creados con versiones anteriores se siguen leyendo")
    }

    private static func health(_ r: DiagnosticRecorder) {
        let s = fresh()
        r.expect(s.readinessToday() == nil, "Sin datos de Salud no se inventa la preparación")

        let days: [HealthDay] = (1...10).reversed().map { back in
            HealthDay(date: today.adding(days: -back), steps: 8000, sleepMinutes: 420, activeKcal: 400,
                      restingHR: 60, hrv: 50)
        }
        let good = HealthSnapshot(days: days + [HealthDay(date: today, steps: 9000, sleepMinutes: 480,
                                                          activeKcal: 500, restingHR: 55, hrv: 60)])
        let bad = HealthSnapshot(days: days + [HealthDay(date: today, steps: 2000, sleepMinutes: 300,
                                                         activeKcal: 100, restingHR: 66, hrv: 40)])
        let g = good.readiness(on: Date()), b = bad.readiness(on: Date())
        r.expect(g.map { $0 >= 80 && $0 <= 100 } == true, "Dormir bien, VFC alta y pulso bajo → preparación alta",
                 "Se obtuvo \(g.map(String.init) ?? "nada")")
        r.expect(b.map { $0 < 60 && $0 >= 0 } == true, "Dormir poco, VFC baja y pulso alto → preparación baja",
                 "Se obtuvo \(b.map(String.init) ?? "nada")")
        // Sueño y corazón (Watch).
        let bed = { (back: Int, h: Int, m: Int) in Calendar.app.date(bySettingHour: h, minute: m, second: 0, of: today.adding(days: -back - 1))! }
        var regular = days.enumerated().map { i, d -> HealthDay in var x = d; x.bedtime = bed(10 - i, 23, 0); return x }
        var night = HealthDay(date: today, steps: 0, sleepMinutes: 480)
        night.bedtime = bed(0, 23, 10); night.sleepAwake = 5
        night.sleepDeep = 80; night.sleepREM = 110; night.sleepCore = 290
        let sGood = HealthSnapshot(days: regular + [night]).sleepScore(on: Date())
        night.sleepMinutes = 300; night.bedtime = bed(0, 2, 30); night.sleepAwake = 70
        let sBad = HealthSnapshot(days: regular + [night]).sleepScore(on: Date())
        r.expect(sGood.map { $0 >= 90 } == true, "8 h, a la hora de siempre y sin despertares → sueño excelente",
                 "Se obtuvo \(sGood.map(String.init) ?? "nada")")
        r.expect(sBad.map { $0 < 50 } == true, "Poco sueño, acostarse tarde y despertares → sueño bajo",
                 "Se obtuvo \(sBad.map(String.init) ?? "nada")")
        r.expect(night.hasStages, "Se detectan las fases de sueño")
        regular[0].sleepMinutes = 0
        r.expect(HealthSnapshot(days: [regular[0]]).sleepScore(on: regular[0].date) == nil, "Sin sueño no hay puntuación")
        r.equal(HealthSnapshot.minutesAfterNoon(bed(0, 1, 0)) > HealthSnapshot.minutesAfterNoon(bed(0, 23, 0)), true,
                "La 1:00 cuenta como más tarde que las 23:00")
        let oldDay = Data(#"{"date":0,"steps":100,"sleepMinutes":420,"activeKcal":50}"#.utf8)
        r.expect((try? JSONDecoder().decode(HealthDay.self, from: oldDay))?.sleepDeep == nil,
                 "Los datos de Salud guardados por versiones anteriores se siguen leyendo")

        r.equal(HealthSnapshot.readinessLabel(85), "Listo para apretar", "85 o más → «Listo para apretar»")
        r.equal(HealthSnapshot.readinessLabel(70), "Entreno moderado", "Entre 60 y 79 → «Entreno moderado»")
        r.equal(HealthSnapshot.readinessLabel(40), "Prioriza recuperar", "Menos de 60 → «Prioriza recuperar»")
        r.equal(good.baseline(\.restingHR, before: Date()), 60, "La media personal no incluye el día de hoy")

        // Señales nocturnas: fiebre o respiración alta bajan la preparación.
        var calm = days.map { d -> HealthDay in var x = d; x.wristTemp = 36.0; x.respiratoryRate = 14; return x }
        var tonight = HealthDay(date: today, steps: 9000, sleepMinutes: 480, activeKcal: 500, restingHR: 55, hrv: 60)
        tonight.wristTemp = 36.05; tonight.respiratoryRate = 14.2
        let normal = HealthSnapshot(days: calm + [tonight])
        tonight.wristTemp = 36.9; tonight.respiratoryRate = 16.5
        let feverish = HealthSnapshot(days: calm + [tonight])
        r.equal(normal.nightSignalScore(on: Date()), 1, "Temperatura y respiración normales no penalizan")
        r.expect((feverish.readiness(on: Date()) ?? 100) < (normal.readiness(on: Date()) ?? 0),
                 "Temperatura y respiración altas bajan la preparación")
        r.equal(feverish.nightSignalWarning(on: Date()), "Temperatura +0.9 °C", "Avisa de la temperatura alta")
        r.equal(normal.nightSignalWarning(on: Date()), nil, "Sin señales raras no hay aviso")
        r.expect(HealthSnapshot(days: days).nightSignalScore(on: days.last!.date) == nil, "Sin reloj no hay señales nocturnas")
        calm[0].wristTemp = nil

        // Hora habitual de acostarse y aviso para dormir.
        let beds = (1...7).reversed().map { back -> HealthDay in
            var d = HealthDay(date: today.adding(days: -back + 1), sleepMinutes: 450)
            d.bedtime = bed(back - 1, back % 2 == 0 ? 23 : 0, back % 2 == 0 ? 30 : 10)  // 23:30 y 0:10
            return d
        }
        let usual = HealthSnapshot(days: beds).usualBedtime(before: Date())
        let clock = usual.map { HealthSnapshot.clockTime(minutesAfterNoon: $0) }
        r.expect(clock.map { ($0.hour == 23 && $0.minute >= 45) || ($0.hour == 0 && $0.minute == 0) } == true,
                 "La hora media entre 23:30 y 0:10 cae cerca de medianoche",
                 "Se obtuvo \(clock.map { "\($0.hour):\($0.minute)" } ?? "nada")")
        r.equal(HealthSnapshot(days: Array(beds.suffix(2))).usualBedtime(before: Date()), nil,
                "Con menos de 3 noches no se calcula la hora habitual")
        r.expect(HealthSnapshot.clockTime(minutesAfterNoon: 690) == (23, 30), "690 min desde mediodía son las 23:30")
        r.expect(HealthSnapshot.clockTime(minutesAfterNoon: 750) == (0, 30), "750 min desde mediodía son las 0:30")
        let sb = fresh()
        sb.data.health = HealthSnapshot(days: beds)
        let reminder = sb.bedtimeReminderTime()
        r.expect(reminder.map { $0.hour == 23 && (15...30).contains($0.minute) } == true,
                 "El aviso para dormir llega 30 min antes de tu hora habitual",
                 "Se obtuvo \(reminder.map { "\($0.hour):\($0.minute)" } ?? "nada")")
        sb.data.bedtimeReminder = false
        r.expect(sb.bedtimeReminderTime() == nil, "Con el aviso para dormir desactivado no se programa")
        sb.data.bedtimeReminder = true
        sb.loadDemoHealth()
        r.expect(sb.bedtimeReminderTime() == nil, "Con datos de ejemplo no se programa el aviso para dormir")
        let oldData = Data(#"{"userName":"Ana"}"#.utf8)
        r.equal((try? JSONDecoder().decode(AppData.self, from: oldData))?.bedtimeReminder, true,
                "El aviso para dormir viene activado en datos anteriores")

        var noSleep = good
        noSleep.days[noSleep.days.count - 1].sleepMinutes = 0
        r.expect(noSleep.readiness(on: Date()) != nil, "Sin sueño registrado se calcula con el pulso y la VFC")

        // Relaciones entre datos.
        let rel = fresh()
        r.expect(rel.insights().isEmpty, "Sin datos no se inventan relaciones")
        var meditate = Habit(name: "Meditar")
        meditate.createdAt = today.adding(days: -40)
        var nights: [HealthDay] = []
        for back in 0...20 {
            let d = today.adding(days: -back)
            let practiced = back % 2 == 1                      // la noche siguiente es la de `back - 1`
            if practiced { meditate.log[DayKey.of(d)] = 1 }
            nights.append(HealthDay(date: d.adding(days: 1), steps: 0, sleepMinutes: practiced ? 480 : 420))
        }
        rel.data.habits = [meditate]
        rel.data.health = HealthSnapshot(days: nights.sorted { $0.date < $1.date })
        let found = rel.insights()
        r.expect(found.first.map { $0.kind == .habitSleep && $0.text.contains("Meditar") && $0.text.contains("60 min más") } == true,
                 "Detecta que los días que meditas duermes 60 min más",
                 "Se obtuvo \(found.first?.text ?? "nada")")
        r.expect(found.first?.positive == true, "Una relación buena se marca en verde")
        rel.data.health = HealthSnapshot(days: Array(nights.sorted { $0.date < $1.date }.suffix(5)))
        r.expect(!rel.insights().contains { $0.kind == .habitSleep }, "Con pocos días no se saca conclusión")
        let demo = fresh()
        demo.loadDemo()
        r.expect(demo.insights().contains { $0.kind == .habitSleep && $0.text.contains("Meditar") },
                 "Los datos de ejemplo muestran una relación (meditar → dormir más)",
                 "Se obtuvo \(demo.insights().map(\.text))")
        // Siri y Atajos.
        let siri = fresh()
        let read = Habit(name: "Leer")
        let water = Habit(name: "Agua", kind: .count, target: 8)
        siri.data.habits = [read, water]
        r.expect(siri.completeHabitFromShortcut(id: read.id)?.hasPrefix("Hecho: «Leer»") == true, "Siri marca un hábito como hecho")
        r.equal(siri.habitValue(siri.data.habits[0], on: Date()), 1, "El hábito queda hecho hoy")
        r.expect(siri.completeHabitFromShortcut(id: read.id)?.contains("ya estaba hecho") == true,
                 "Marcarlo otra vez con Siri no lo desmarca")
        r.equal(siri.habitValue(siri.data.habits[0], on: Date()), 1, "Sigue hecho tras repetir la orden")
        r.equal(siri.completeHabitFromShortcut(id: water.id), "Apuntado: «Agua» 1 de 8.", "En un contador, Siri suma uno")
        r.equal(siri.completeHabitFromShortcut(id: UUID()), nil, "Un hábito que no existe no se marca")
        let plan = WorkoutTemplate(name: "Torso", exercises: [])
        siri.data.templates = [plan]
        r.equal(siri.startWorkoutFromShortcut(templateID: plan.id), "Empieza «Torso». ¡A por ello!", "Siri empieza la rutina elegida")
        r.expect(siri.activeSession?.name == "Torso" && siri.requestedTab == .workout, "Se abre Entreno con el entreno en curso")
        r.equal(siri.startWorkoutFromShortcut(templateID: nil), "Ya tienes «Torso» en curso.", "Con un entreno en curso no empieza otro")
        r.expect(siri.sleepSummaryText().hasPrefix("No tengo datos"), "Sin Salud, Siri lo dice en vez de inventar")
        siri.loadDemoHealth()
        r.expect(siri.sleepSummaryText().hasPrefix("Anoche dormiste") && siri.sleepSummaryText().contains("Preparación"),
                 "Siri resume tu sueño y tu preparación", siri.sleepSummaryText())
        r.expect(!siri.daySummaryText().isEmpty, "Siri resume lo que te queda hoy")

        r.expect(AppStore.compare([(true, 1), (true, 1), (true, 1), (true, 1), (false, 0), (false, 0), (false, 0)]) == nil,
                 "Hacen falta al menos 4 días en cada grupo")

        s.loadDemoHealth()
        r.equal(s.data.health?.days.count, 30, "Los datos de ejemplo cubren 30 días")
        r.expect(s.readinessToday().map { (0...100).contains($0) } == true, "La preparación está entre 0 y 100")

        let week = s.report(.week)
        r.equal(week.bars.count, 7, "El informe semanal tiene 7 barras")
        r.equal(week.bars.filter(\.isCurrent).count, 1, "El informe semanal resalta solo hoy")
        r.equal(week.metricName, "Preparación media", "Con datos de Salud el informe muestra la preparación")
        r.equal(s.report(.year).bars.count, 12, "El informe anual tiene 12 meses")
        r.expect((4...6).contains(s.report(.month).bars.count), "El informe mensual tiene una barra por semana")
        r.expect(!s.coachInsight(week).isEmpty, "El Coach Life OS escribe un resumen")

        let empty = fresh()
        r.equal(empty.report(.week).metricName, "Minutos de entreno al día",
                "Sin datos de Salud el informe muestra minutos de entreno")

        trainingWithHealth(r, good: good, bad: bad)
    }

    /// Aviso de preparación baja, versión suave y copia de entrenos en Salud.
    private static func trainingWithHealth(_ r: DiagnosticRecorder, good: HealthSnapshot, bad: HealthSnapshot) {
        let s = fresh()
        r.expect(s.lowReadinessToday() == nil, "Sin datos de Salud no hay aviso de preparación baja")
        s.data.health = good
        r.expect(s.lowReadinessToday() == nil, "Con buena preparación no hay aviso")
        s.data.health = bad
        r.expect(s.lowReadinessToday().map { $0 < 60 } == true, "Con preparación baja aparece el aviso")

        // Versión suave
        let warm = SetLog(reps: 10, weight: 40, isWarmup: true)
        let heavy = ExerciseLog(exerciseID: "x", sets: [warm] + (0..<4).map { _ in SetLog(reps: 8, weight: 100) })
        let small = ExerciseLog(exerciseID: "y", sets: (0..<2).map { _ in SetLog(reps: 12, weight: 2.5) })
        let mid = ExerciseLog(exerciseID: "z", sets: (0..<3).map { _ in SetLog(reps: 10, weight: 20) })
        let light = AppStore.lightened([heavy, small, mid], increment: 2.5)
        r.equal(light[0].sets.filter { !$0.isWarmup }.count, 3, "Versión suave: 4 series de trabajo pasan a 3")
        r.equal(light[0].sets.first?.weight, 40, "Versión suave: el calentamiento no cambia")
        r.equal(light[0].sets.last?.weight, 90, "Versión suave: 100 kg pasan a 90 kg")
        r.equal(light[2].sets.first?.weight, 17.5, "Versión suave: 20 kg pasan a 17,5 kg (múltiplo del incremento)")
        r.equal(light[1].sets.count, 2, "Versión suave: con 2 series no se quita ninguna")
        r.equal(light[1].sets.first?.weight, 2.5, "Versión suave: un peso que no se puede bajar se deja igual")

        guard let plan = StarterPlans.all.first else { return }
        s.install(plan)
        let t = s.data.templates.first
        s.startWorkout(from: t, lighter: true)
        r.expect(s.activeSession?.isLight == true, "El entreno suave se nombra «… · suave»")
        if var a = s.activeSession, !a.exercises.isEmpty {
            a.exercises[0].sets[0].done = true
            s.activeSession = a
        }
        s.finishWorkout()
        s.repeatLastWorkout()
        r.equal(s.activeSession?.name, t?.name, "Repetir un entreno suave en versión normal recupera su nombre")
        s.discardWorkout()

        // Copia en Salud (en modo memoria nunca se escribe en la app Salud real)
        func finishOne(_ store: AppStore) {
            store.startWorkout(from: t)
            if var a = store.activeSession, !a.exercises.isEmpty {
                a.exercises[0].sets[0].done = true
                store.activeSession = a
            }
            store.finishWorkout()
        }
        let off = fresh()
        off.install(plan)
        finishOne(off)
        r.expect(off.data.sessions.last.map { $0.savedToHealth == nil } == true,
                 "Sin Salud conectada el entreno no queda pendiente de copiar")
        let on = fresh()
        on.install(plan)
        on.data.healthLinked = true
        finishOne(on)
        r.equal(on.data.sessions.last?.savedToHealth, false, "Con Salud conectada el entreno queda pendiente de copiar")
        r.equal(on.workoutsPendingHealth().count, 1, "Hay 1 entreno pendiente de copiar en Salud")
        r.equal(on.workoutsPendingHealth(now: Date().adding(days: 8)).count, 0,
                "Los pendientes de más de 7 días ya no se reintentan")
        on.data.saveWorkoutsToHealth = false
        finishOne(on)
        r.expect(on.data.sessions.last.map { $0.savedToHealth == nil } == true,
                 "Con la opción apagada el entreno no se copia en Salud")

        // Los entrenos guardados antes de esta versión se siguen leyendo.
        if let session = on.data.sessions.first,
           let json = try? JSONEncoder().encode(session),
           var dict = try? JSONSerialization.jsonObject(with: json) as? [String: Any] {
            dict.removeValue(forKey: "savedToHealth")
            let old = try? JSONSerialization.data(withJSONObject: dict)
            let decoded = old.flatMap { try? JSONDecoder().decode(WorkoutSession.self, from: $0) }
            r.expect(decoded != nil && decoded?.savedToHealth == nil, "Un entreno guardado sin el campo de Salud se sigue leyendo")
        }
    }

    // MARK: DetoxM

    private static func detox(_ r: DiagnosticRecorder) {
        let s = fresh()
        r.expect(!s.detoxSummary(on: Date()).hasData, "Sin datos de uso, DetoxM no se inventa cifras")
        s.loadDemoUsage()
        let sum = s.detoxSummary(on: Date())
        r.expect(sum.hasData, "Con datos de uso hay resumen del día")
        r.equal(sum.total, sum.productive + sum.neutral + sum.unproductive,
                "El total es la suma de productivo, neutral e improductivo")
        r.expect((0...1).contains(sum.productivity), "La productividad va de 0 a 100 %")
        r.equal(s.hourly(on: Date()).count, 24, "El uso por horas tiene 24 franjas")

        if let app = s.apps(on: Date()).first(where: { s.category(of: $0) != .productive }) {
            s.setCategory(.productive, for: app)
            r.equal(s.category(of: app), AppCategory.productive, "Puedes cambiar la categoría de una app")
            r.equal(s.detoxSummary(on: Date()).productive, sum.productive + app.seconds,
                    "Cambiar la categoría recalcula el tiempo productivo")
        }

        s.startDetox(minutes: 30)
        r.expect(s.activeDetox?.goalMinutes == 30, "Empezar una desconexión la deja en marcha")
        s.startDetox(minutes: 10)
        r.equal(s.data.detoxSessions.filter { $0.end == nil }.count, 1, "No puede haber dos desconexiones a la vez")
        s.stopDetox()
        r.expect(s.activeDetox == nil && s.data.detoxSessions.last?.end != nil, "Parar la desconexión la guarda")
        r.equal(DetoxSession(start: Date().addingTimeInterval(-1900), end: Date(), goalMinutes: 30).reachedGoal, true,
                "Llegar a los minutos objetivo cuenta como conseguido")
        r.equal(4380.usageText, "1h 13m", "Los tiempos se escriben como «1h 13m»")
    }

    // MARK: Récords y progresión

    private static func records(_ r: DiagnosticRecorder) {
        r.equal(AppStore.oneRM(weight: 100, reps: 1), 100, "Con una repetición, el 1RM es el propio peso")
        r.equal(AppStore.oneRM(weight: 60, reps: 20), AppStore.oneRM(weight: 60, reps: 12),
                "Con muchas repeticiones el 1RM no se dispara")

        let s = fresh()
        let id = ExerciseLibrary.all.first!.id
        func session(_ daysAgo: Int, _ sets: [(Double, Int)], warmup: Bool = false) -> WorkoutSession {
            WorkoutSession(name: "Prueba", start: Date().adding(days: -daysAgo), end: Date().adding(days: -daysAgo),
                           exercises: [ExerciseLog(exerciseID: id, sets: sets.map {
                               SetLog(reps: $0.1, weight: $0.0, done: true, isWarmup: warmup) }, restSeconds: 90)])
        }
        r.expect(!s.isPR(exerciseID: id, set: SetLog(reps: 5, weight: 40, done: true)),
                 "La primera vez que haces un ejercicio no salta un récord")

        let first = session(10, [(50, 8), (50, 8)])
        s.data.sessions = [first]
        r.expect(s.recordHits(in: first).isEmpty, "Tu primera sesión de un ejercicio no cuenta como récord")

        var live = session(0, [(55, 8)])
        live.exercises[0].sets.append(SetLog(reps: 8, weight: 55, done: true))
        r.expect(s.isPR(exerciseID: id, set: live.exercises[0].sets[0], in: WorkoutSession(name: "x", start: Date(),
                 exercises: [ExerciseLog(exerciseID: id, sets: [live.exercises[0].sets[0]], restSeconds: 90)])),
                 "Más peso que nunca salta como récord en directo")
        r.expect(!s.isPR(exerciseID: id, set: live.exercises[0].sets[1], in: live),
                 "Repetir el mismo peso en la misma sesión no vuelve a avisar")
        r.expect(!s.isPR(exerciseID: id, set: SetLog(reps: 8, weight: 100, done: true, isWarmup: true)),
                 "Las series de calentamiento no son récords")

        let heavier = session(5, [(55, 8)])
        s.data.sessions.append(heavier)
        let hits = s.recordHits(in: heavier)
        r.equal(hits.first?.kind, .weight, "Subir de peso cuenta como récord de peso")
        r.equal(hits.first?.previous, 50, "El récord recuerda tu mejor peso anterior")

        let moreReps = session(2, [(55, 10)])
        s.data.sessions.append(moreReps)
        r.equal(s.recordHits(in: moreReps).first?.kind, .oneRM, "Más reps con el mismo peso mejora el 1RM estimado")
        r.expect(s.recordHits(in: session(1, [(40, 5)])).isEmpty, "Una sesión floja no tiene récords")

        let history = s.oneRMHistory(for: id)
        r.equal(history.count, 3, "La gráfica tiene un punto por sesión")
        r.expect(zip(history, history.dropFirst()).allSatisfy { $0.date < $1.date }, "La gráfica va en orden de fechas")
        r.expect(history.last.map { abs($0.oneRM - AppStore.oneRM(weight: 55, reps: 10)) < 0.01 } == true,
                 "Cada punto es la mejor serie de la sesión")
        r.equal(s.recentRecordExerciseIDs(), [id], "Los récords de esta semana se marcan como nuevos")

        s.data.weightIncrement = 2.5
        let plan10 = WorkoutTemplate(name: "T", exercises: [PlannedExercise(exerciseID: id, sets: 1, reps: 10, weight: 55)])
        let plan12 = WorkoutTemplate(name: "U", exercises: [PlannedExercise(exerciseID: id, sets: 1, reps: 12, weight: 55)])
        s.data.templates = [plan12, plan10]
        for i in s.data.sessions.indices { s.data.sessions[i].templateID = plan10.id }
        r.equal(s.nextWeightAdvice(for: id)?.weight, 57.5, "Si cumpliste las reps, la próxima vez propone subir")
        r.expect(s.nextWeightAdvice(for: id)?.reason.contains("10 reps") == true,
                 "Las reps objetivo salen de la rutina de esa sesión, no de otra")
        for i in s.data.sessions.indices { s.data.sessions[i].templateID = plan12.id }
        r.equal(s.nextWeightAdvice(for: id)?.weight, 55, "Si no llegaste a las reps, propone mantener el peso")
        s.data.sessions.append(session(0, [(20, 15)], warmup: true))
        r.equal(s.nextWeightAdvice(for: id)?.weight, 55, "Un entreno solo de calentamiento no cambia el peso propuesto")

        let pr = s.personalRecords().first { $0.exercise.id == id }!
        r.expect(s.isRecentRecord(pr), "La marca batida esta semana sale como NUEVA")
        let old = fresh()
        old.data.sessions = [session(30, [(100, 10)]), session(20, [(90, 8)]), session(2, [(105, 1)])]
        let oldPR = old.personalRecords().first { $0.exercise.id == id }!
        r.expect(oldPR.weight == 100 && !old.isRecentRecord(oldPR),
                 "Si esta semana solo subiste de peso, la marca de 1RM antigua no sale como NUEVA")

        s.lastWorkoutRecords = s.recordHits(in: moreReps)
        s.lastWorkoutRecordsSession = moreReps.id
        r.expect(!s.visibleWorkoutRecords.isEmpty, "Al terminar se ven los récords del entreno")
        s.data.sessions.removeAll { $0.id == moreReps.id }
        r.expect(s.visibleWorkoutRecords.isEmpty, "Si borras ese entreno, sus récords dejan de verse")
    }

    // MARK: Calendario y Recordatorios del iPhone

    private static func deviceSync(_ r: DiagnosticRecorder) {
        typealias S = DeviceSync
        let a = UUID(), b = UUID(), c = UUID()
        func app(_ id: UUID, _ fp: String, key: String? = nil, exportable: Bool = true) -> S.AppItem {
            S.AppItem(id: id, key: key, fp: fp, exportable: exportable)
        }
        func ext(_ id: String, _ fp: String, readOnly: Bool = false) -> S.ExtItem {
            S.ExtItem(id: id, key: "k-" + id, fp: fp, readOnly: readOnly)
        }
        let gone: (String) -> Bool = { _ in false }

        var p = S.plan(app: [app(a, "x")], ext: [ext("e1", "x")], links: [a: .init(ext: "e1", fp: "x")], extExists: gone)
        r.expect(p.steps.isEmpty, "Sin cambios, no se toca nada")

        p = S.plan(app: [app(a, "nuevo")], ext: [ext("e1", "x")], links: [a: .init(ext: "e1", fp: "x")], extExists: gone)
        r.equal(p.steps, [.push(app: a, ext: "e1")], "Un cambio en la app se lleva al iPhone")
        r.equal(p.links[a]?.fp, "nuevo", "Tras subirlo, el enlace recuerda la versión nueva")

        p = S.plan(app: [app(a, "x")], ext: [ext("e1", "iphone")], links: [a: .init(ext: "e1", fp: "x")], extExists: gone)
        r.equal(p.steps, [.pull(app: a, ext: "e1")], "Un cambio en el iPhone se trae a la app")

        p = S.plan(app: [app(a, "app")], ext: [ext("e1", "iphone")], links: [a: .init(ext: "e1", fp: "x")], extExists: gone)
        r.equal(p.steps, [.pull(app: a, ext: "e1")], "Si cambia en los dos sitios, gana el iPhone")

        p = S.plan(app: [app(a, "app")], ext: [ext("e1", "x", readOnly: true)], links: [a: .init(ext: "e1", fp: "x")], extExists: gone)
        r.equal(p.steps, [.pull(app: a, ext: "e1")], "En calendarios de solo lectura no se escribe")

        p = S.plan(app: [], ext: [ext("e1", "x")], links: [a: .init(ext: "e1", fp: "x")], extExists: gone)
        r.equal(p.steps, [.deleteExt("e1")], "Borrar en la app lo borra en el iPhone")

        p = S.plan(app: [app(a, "x")], ext: [], links: [a: .init(ext: "e1", fp: "x")], extExists: gone)
        r.equal(p.steps, [.deleteApp(a)], "Borrar en el iPhone lo borra en la app")

        p = S.plan(app: [app(a, "x")], ext: [], links: [a: .init(ext: "e1", fp: "x")], extExists: { _ in true })
        r.expect(p.steps.isEmpty && p.links[a] != nil, "Lo que sigue en el iPhone fuera de las fechas leídas no se borra")

        p = S.plan(app: [app(b, "y")], ext: [ext("e2", "z")], links: [:], extExists: gone)
        r.equal(Set(p.steps), [.importNew(ext: "e2"), .exportNew(app: b)], "Lo nuevo de cada lado se crea en el otro")

        p = S.plan(app: [app(b, "y", exportable: false)], ext: [], links: [:], extExists: gone)
        r.expect(p.steps.isEmpty, "Los recordatorios ya hechos no se suben")

        p = S.plan(app: [app(c, "z", key: "k-e3")], ext: [ext("e3", "z")], links: [:], extExists: gone)
        r.expect(p.steps.isEmpty && p.links[c]?.ext == "e3",
                 "Un elemento que ya llegó desde otro dispositivo se enlaza, no se duplica")

        let many = (0..<12).map { i in (UUID(), "e\(i)") }
        let links = Dictionary(uniqueKeysWithValues: many.map { ($0.0, S.Link(ext: $0.1, fp: "x")) })
        p = S.plan(app: [], ext: many.map { ext($0.1, "x") }, links: links, extExists: gone)
        r.expect(!p.steps.contains { if case .deleteExt = $0 { return true }; return false } && p.skippedDeletes == 12,
                 "Si desaparecen muchos de golpe de la app, no se borran del iPhone")

        // Los campos van y vuelven sin cambiar (si no, se sincronizaría sin parar).
        let start = Calendar.app.date(bySettingHour: 10, minute: 0, second: 0, of: Date())!
        var ev = CalendarEvent(title: "Dentista", start: start, end: start.addingTimeInterval(3600), notes: "Llevar informe")
        var back = CalendarEvent(title: "", start: Date(), end: Date())
        S.EventFields(ev).apply(to: &back)
        r.equal(S.EventFields(back).fp, S.EventFields(ev).fp, "Un evento con hora se copia igual en los dos sentidos")
        ev.allDay = true
        let ekStyle = S.EventFields(title: "Dentista", notes: "Llevar informe", allDay: true, start: start.startOfDay,
                                    end: start.startOfDay.addingTimeInterval(86399), alertMinutes: 10)
        ev.start = start.startOfDay; ev.end = start.startOfDay.adding(days: 1)
        r.equal(S.EventFields(ev).fp, ekStyle.fp, "Un evento de día completo es el mismo aunque el iPhone lo acabe a las 23:59")

        let now = Calendar.app.date(bySettingHour: 12, minute: 0, second: 0, of: Date())!
        let cases: [ReminderItem] = [
            ReminderItem(title: "Bandeja"),
            ReminderItem(title: "Mañana", bucket: .tomorrow, dueDate: now.adding(days: 1).startOfDay),
            ReminderItem(title: "Con hora", bucket: .scheduled, dueDate: now.adding(days: 3), hasAlarm: true),
            ReminderItem(title: "Hecho", bucket: .today, dueDate: now.startOfDay, isDone: true, priority: true),
        ]
        for item in cases {
            var copy = ReminderItem(title: "")
            S.ReminderFields(item, today: now).apply(to: &copy, now: now)
            r.equal(S.ReminderFields(copy, today: now).fp, S.ReminderFields(item, today: now).fp,
                    "El recordatorio «\(item.title)» se copia igual en los dos sentidos")
            r.equal(copy.bucket, item.bucket, "El recordatorio «\(item.title)» queda en su sitio")
        }
        r.equal(S.ReminderFields(ReminderItem(title: "Hoy", bucket: .today), today: now).due, .day(now.startOfDay),
                "Un recordatorio de Hoy sin fecha sale hoy en el iPhone")

        let s = fresh()
        s.data.reminders = [ReminderItem(title: "Hoy", bucket: .today)]
        s.prepareRemindersForDeviceSync(now: now)
        r.equal(s.data.reminders[0].dueDate, now.startOfDay, "Antes de sincronizar, «Hoy» se fecha hoy")
        r.equal(s.deviceSyncAppReminders(now: now).first?.exportable, true, "Los recordatorios pendientes se suben")
    }

    // MARK: En directo

    private static func liveActivities(_ r: DiagnosticRecorder) {
        #if canImport(ActivityKit) && os(iOS)
        let s = fresh()
        guard let plan = StarterPlans.all.first else { return }
        s.install(plan)
        guard let t = s.data.templates.first else { return }
        s.startWorkout(from: t)
        guard var session = s.activeSession else { return r.expect(false, "Hay entreno en curso") }
        let total = session.exercises.flatMap(\.sets).count
        let running = LiveActivities.workoutState(session, restEnd: nil, nextExercise: s.nextExerciseName)
        r.expect(running.end == nil && running.countdownLabel == nil, "Sin descanso, la isla cuenta el tiempo del entreno")
        r.equal(running.progress, 0, "Al empezar, el progreso del entreno es 0")
        r.equal(running.title, t.name, "La isla muestra el nombre del entreno")

        session.exercises[0].sets[0].done = true
        let restEnd = Date().addingTimeInterval(90)
        let resting = LiveActivities.workoutState(session, restEnd: restEnd, nextExercise: "Press militar")
        r.equal(resting.end, restEnd, "En el descanso la isla cuenta hacia atrás")
        r.equal(resting.countdownLabel, "Descanso", "La cuenta atrás se llama «Descanso»")
        r.equal(resting.subtitle, "Siguiente: Press militar", "En el descanso se ve el siguiente ejercicio")
        r.equal(resting.progress, 1 / Double(total), "El progreso cuenta las series hechas")
        let over = LiveActivities.workoutState(session, restEnd: Date().addingTimeInterval(-5), nextExercise: nil)
        r.expect(over.end == nil, "Un descanso ya pasado vuelve al tiempo del entreno")
        s.discardWorkout()

        let detox = DetoxSession(start: Date().addingTimeInterval(-600), end: nil, goalMinutes: 30)
        let d = LiveActivities.detoxState(detox)
        r.expect(d.end.map { abs($0.timeIntervalSince(detox.start) - 1800) < 1 } ?? false,
                 "La desconexión cuenta atrás hasta su objetivo")
        let reached = LiveActivities.detoxState(DetoxSession(start: Date().addingTimeInterval(-2000), end: nil, goalMinutes: 30))
        r.expect(reached.end == nil && reached.subtitle == "Objetivo cumplido",
                 "Al pasar el objetivo, la desconexión pasa a contar el tiempo")
        #endif
    }

    // MARK: Semana

    private static func weekly(_ r: DiagnosticRecorder) {
        let s = fresh()
        // Un miércoles fijo para que la prueba no dependa del día en que se ejecuta.
        let wed = Calendar.app.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 12))!
        let mon = wed.startOfWeek
        var read = Habit(name: "Leer")
        for i in 0..<3 { read.log[DayKey.of(mon.adding(days: i))] = 1 }          // lun-mié: 3/3
        read.log[DayKey.of(mon.adding(days: -7))] = 1                           // semana anterior: 1/7
        read.createdAt = mon.adding(days: -14)
        var med = Habit(name: "Meditar", kind: .minutes, target: 10)
        med.log[DayKey.of(mon)] = 10                                            // 1/3
        med.createdAt = mon.adding(days: -14)
        s.upsert(read)
        s.upsert(med)
        var gym = WorkoutSession(name: "Empuje", start: mon.adding(days: 1), exercises: [])
        gym.end = gym.start.addingTimeInterval(3600)
        s.data.sessions = [gym]
        s.data.weeklyWorkoutGoal = 3
        s.updateDay(mon) { $0.focusMinutes = 25 }
        s.updateDay(mon.adding(days: 1)) { $0.focusMinutes = 20 }

        let hd = { (d: Date, h: Int, m: Int, rhr: Double) -> HealthDay in
            var x = HealthDay(date: d, sleepMinutes: 450, restingHR: rhr); x.sleepAwake = 10
            x.bedtime = Calendar.app.date(bySettingHour: h, minute: m, second: 0, of: d.adding(days: -1)); return x
        }
        s.data.health = HealthSnapshot(days:
            (1...7).reversed().map { hd(mon.adding(days: -$0), 23, 0, 58) } +
            [hd(mon, 23, 0, 61), hd(mon.adding(days: 1), 23, 20, 61), hd(mon.adding(days: 2), 1, 30, 61)])

        let rev = s.weeklyReview(for: wed, now: wed)
        r.equal(rev.avgRestingHR, 61, "El informe semanal calcula el pulso en reposo medio")
        r.equal(rev.restingHRDelta, 3, "Compara el pulso en reposo con la semana anterior")
        r.equal("\(rev.regularNights)/\(rev.trackedNights)", "2/3", "Cuenta las noches a tu hora habitual")
        r.expect(rev.avgSleepScore.map { (0...100).contains($0) } == true, "Calcula la calidad media del sueño")
        r.expect(rev.sleepScoreDelta != nil, "Compara la calidad del sueño con la semana anterior")
        r.expect(s.weeklyInsight(rev).contains("pulso en reposo"), "El resumen avisa si sube el pulso en reposo")
        r.equal(rev.daysElapsed, 3, "La semana solo cuenta los días ya vividos")
        r.equal(rev.habits.first { $0.habit.name == "Leer" }.map { "\($0.done)/\($0.due)" }, "3/3", "Cuenta los días cumplidos de cada hábito")
        r.expect(abs((rev.habitRate ?? 0) - 4.0 / 6.0) < 0.001, "El % de hábitos es la media de los días",
                 "Se obtuvo \(rev.habitRate ?? -1)")
        r.expect((rev.habitRateDelta ?? 0) > 0, "Compara los hábitos con la semana anterior")
        r.equal(rev.best?.habit.name, "Leer", "Destaca el hábito mejor cumplido")
        r.equal(rev.weakest?.habit.name, "Meditar", "Señala el hábito a mejorar")
        r.equal(rev.workouts, 1, "Cuenta los entrenos de la semana")
        r.equal(rev.focusMinutes, 45, "Suma los minutos de foco")
        r.expect(s.weeklyInsight(rev).contains("Meditar"), "El resumen sugiere en qué centrarse")

        let sat = mon.adding(days: 5), sun = mon.adding(days: 6), nextMon = mon.adding(days: 7)
        let at19 = { (d: Date) in Calendar.app.date(bySettingHour: 19, minute: 0, second: 0, of: d)! }
        r.equal(s.nextWeeklyReviewReminder(now: wed), at19(sun), "El aviso de revisión es el domingo a las 19:00")
        r.equal(s.nextWeeklyReviewReminder(now: sun.addingTimeInterval(3600 * 20)), at19(sun.adding(days: 7)),
                "Pasada la hora del domingo, el aviso pasa al domingo siguiente")
        s.data.weeklyReviewReminder = false
        r.equal(s.nextWeeklyReviewReminder(now: wed), nil, "Con el aviso desactivado no se programa nada")
        s.data.weeklyReviewReminder = true
        r.equal(s.weekToReview(now: wed), nil, "Entre semana no pide revisar")
        r.equal(s.weekToReview(now: sat), mon, "El sábado pide revisar la semana actual")
        r.equal(s.weekToReview(now: nextMon.addingTimeInterval(3600 * 9)), mon, "El lunes pide revisar la semana que terminó")
        s.saveWeeklyReview(week: sun, wentWell: "Constancia", toChange: "Dormir más", nextIntention: "Menos móvil", now: sun)
        r.equal(s.weekToReview(now: sun), nil, "Una semana revisada ya no se vuelve a pedir")
        r.equal(s.nextWeeklyReviewReminder(now: sat), at19(sun.adding(days: 7)),
                "Con la semana ya revisada, el aviso es para el domingo siguiente")
        r.equal(s.weekNote(nextMon.adding(days: 2)).intention, "Menos móvil", "La intención se guarda para la semana siguiente")
        r.equal(s.weekNote(wed).wentWell, "Constancia", "La reflexión queda guardada en su semana")

        if let raw = Backup.encode(s.data), let back = Backup.decode(raw) {
            r.equal(back.weeks[AppStore.weekKey(wed)]?.toChange, "Dormir más", "Las revisiones se incluyen en las copias de seguridad")
        } else {
            r.expect(false, "Las revisiones se incluyen en las copias de seguridad")
        }
    }

    // MARK: Datos

    private static func account(_ r: DiagnosticRecorder) {
        // Sincronización con la cuenta.
        typealias D = SyncService.Decision
        func decide(_ remote: String?, _ known: String?, dirty: Bool, li: Int = 5, ri: Int = 5) -> D {
            SyncService.decide(remoteStamp: remote, knownStamp: known, dirty: dirty, localItems: li, remoteItems: ri)
        }
        r.equal(decide(nil, nil, dirty: false), D.upload, "Cuenta vacía y datos aquí → se suben")
        r.equal(decide(nil, nil, dirty: false, li: 0), D.nothing, "Cuenta vacía y nada aquí → no se hace nada")
        r.equal(decide("a", nil, dirty: true, li: 50, ri: 3), D.download, "Primera vez en un dispositivo → manda lo de la cuenta")
        r.equal(decide("a", nil, dirty: true, li: 9, ri: 0), D.upload, "Primera vez con la cuenta vacía → se suben los datos de aquí")
        r.equal(decide("a", "a", dirty: false), D.nothing, "Sin cambios en ningún lado → nada")
        r.equal(decide("a", "a", dirty: true), D.upload, "Cambios solo aquí → se suben")
        r.equal(decide("b", "a", dirty: false), D.download, "Cambios solo en otro dispositivo → se bajan")
        r.equal(decide("b", "a", dirty: true), D.upload, "Cambios en los dos: no se baja encima de los de aquí (se suben)")

        var local = AppData()
        local.userName = "Ana"
        local.habits = [Habit(name: "Leer", weekdays: [2, 4, 6])]
        local.health = HealthSnapshot(days: [HealthDay(date: today, sleepMinutes: 400)])
        local.healthLinked = true
        let payload = SyncService.payload(local)
        let keys = payload.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }.map { Set($0.keys) } ?? []
        r.expect(!keys.isEmpty && keys.isDisjoint(with: SyncService.deviceOnlyKeys), "Salud y Tiempo de uso no se suben a la cuenta")
        var other = AppData()
        other.healthLinked = false
        let merged = payload.flatMap { SyncService.merged(remote: $0, keepingDeviceFieldsOf: other) }
        r.expect(merged?.userName == "Ana" && merged?.habits.first?.weekdays == [2, 4, 6], "Los datos bajados llegan completos")
        r.expect(merged?.health == nil && merged?.healthLinked == false, "Al bajar datos se conserva la Salud de este dispositivo")
        let a = Data(#"{"h":[{"d":[2,4,6],"n":"x"}],"t":["b","a"]}"#.utf8)
        let b = Data(#"{"t":["a","b"],"h":[{"n":"x","d":[6,2,4]}]}"#.utf8)
        r.equal(SyncService.digest(a), SyncService.digest(b), "El orden de los conjuntos no cuenta como cambio")
        r.expect(SyncService.digest(a) != SyncService.digest(Data(#"{"h":[{"d":[2,4],"n":"x"}]}"#.utf8)), "Un cambio real sí cambia la huella")
        let micro = SyncService.parseDate("2026-12-21T16:40:00.123456+00:00")
        r.expect(micro.map { abs($0.timeIntervalSince1970 - 1_797_871_200.123) < 0.01 } == true,
                 "Se leen las fechas del servidor con microsegundos", micro.map { "\($0.timeIntervalSince1970)" } ?? "nada")
        r.expect(SyncService.parseDate("2026-12-21T16:40:00+00:00") != nil, "Y sin decimales")

        r.expect(AuthService.isValidEmail("ana@correo.es"), "Un correo normal es válido")
        r.expect(!AuthService.isValidEmail("ana@correo") && !AuthService.isValidEmail("ana correo.es"), "Un correo incompleto no es válido")
        r.equal(AuthService.sha256("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", "El nonce de Apple se cifra con SHA-256")
        r.equal(AuthService.randomNonce().count, 32, "El nonce tiene 32 caracteres")
        r.expect(AuthService.isCallback(URL(string: "ritmo://auth-callback#access_token=x")!), "Se reconoce el enlace del correo")
        r.expect(!AuthService.isCallback(URL(string: "ritmo://home")!), "Los enlaces de widgets no son de acceso")
        r.equal(AuthService.message(for: ["error_code": "otp_expired"], status: 403),
                "El código no es válido o ha caducado. Pide uno nuevo.", "Los errores de Supabase salen en español")
    }

    private static func dataChecks(_ r: DiagnosticRecorder) {
        let s = fresh()
        s.loadDemo()
        let d = s.data
        r.expect(!d.events.isEmpty && !d.reminders.isEmpty && !d.habits.isEmpty && !d.routines.isEmpty
                 && !d.challenges.isEmpty && !d.templates.isEmpty && !d.sessions.isEmpty
                 && !d.usage.isEmpty && d.health != nil,
                 "Los datos de ejemplo rellenan todas las secciones")

        do {
            let raw = try JSONEncoder().encode(d)
            let back = try JSONDecoder().decode(AppData.self, from: raw)
            r.expect(back.events.count == d.events.count && back.reminders.count == d.reminders.count
                     && back.habits.count == d.habits.count && back.routines.count == d.routines.count
                     && back.challenges.count == d.challenges.count && back.templates.count == d.templates.count
                     && back.sessions.count == d.sessions.count && back.bodyWeights.count == d.bodyWeights.count
                     && back.usage.count == d.usage.count && back.health?.days.count == d.health?.days.count
                     && back.userName == d.userName && back.habits.map(\.log) == d.habits.map(\.log),
                     "Guardar y volver a leer conserva todos los datos")
        } catch {
            r.expect(false, "Guardar y volver a leer conserva todos los datos", "\(error)")
        }

        let blank = try? JSONDecoder().decode(AppData.self, from: Data("{}".utf8))
        r.expect(blank?.waterGoal == 8 && blank?.events.isEmpty == true, "Un archivo vacío se abre con valores por defecto")

        let future = try? JSONDecoder().decode(AppData.self, from: Data(#"{"userName":"Ana","campoNuevo":1}"#.utf8))
        r.equal(future?.userName, "Ana", "Un archivo de una versión más nueva se sigue pudiendo abrir")

        let v1 = try? JSONDecoder().decode(AppData.self, from: Data(#"{"seeded":true}"#.utf8))
        r.equal(v1?.onboarded, true, "Quien venía de la versión 1 no vuelve a ver la bienvenida")

        if let url = s.exportURL() {
            let dec = JSONDecoder()
            dec.dateDecodingStrategy = .iso8601
            let ok = (try? Data(contentsOf: url)).flatMap { try? dec.decode(AppData.self, from: $0) } != nil
            r.expect(ok, "La copia de seguridad (JSON) se puede volver a leer")
            try? FileManager.default.removeItem(at: url)
        } else {
            r.expect(false, "Se puede exportar una copia de seguridad")
        }

        // Copias de seguridad
        if let raw = Backup.encode(d), let back = Backup.decode(raw) {
            r.expect(back.habits.map(\.log) == d.habits.map(\.log) && back.events.count == d.events.count
                     && back.sessions.count == d.sessions.count,
                     "Una copia automática se vuelve a leer con todos los datos")
        } else {
            r.expect(false, "Una copia automática se vuelve a leer con todos los datos")
        }
        let internalFormat = (try? JSONEncoder().encode(d)).flatMap(Backup.decode)
        r.equal(internalFormat?.events.count, d.events.count, "Se puede restaurar también el archivo interno de la app")
        r.expect(Backup.decode(Data(#"{"foo":1}"#.utf8)) == nil && Backup.decode(Data("hola".utf8)) == nil,
                 "Un archivo que no es de Life OS no se acepta como copia")

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("lifeos-prueba-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        do {
            for back in stride(from: 5, through: 0, by: -1) {
                try Backup.write(Data("{\"seeded\":true,\"userName\":\"\(back)\"}".utf8), to: dir, keep: 3,
                                 includeLatest: true, now: today.adding(days: -back))
            }
            let dated = Backup.datedBackups(in: dir).map(\.lastPathComponent)
            r.equal(dated, [0, 1, 2].map { Backup.datedName(for: today.adding(days: -$0)) },
                    "Se guarda una copia por día y se borran las más antiguas")
            let latest = try Data(contentsOf: dir.appendingPathComponent(Backup.latestName))
            r.equal(Backup.decode(latest)?.userName, "0", "La copia «más reciente» es la última que se hizo")
        } catch {
            r.expect(false, "Se guarda una copia por día y se borran las más antiguas", "\(error)")
        }

        let rs = fresh()
        rs.data.userName = "Antes"
        var restored = d
        restored.onboarded = false
        rs.restore(restored)
        r.expect(rs.data.userName == d.userName && rs.data.habits.count == d.habits.count && rs.data.onboarded,
                 "Restaurar una copia sustituye los datos (sin volver a la bienvenida)")
        rs.performUndo()
        r.equal(rs.data.userName, "Antes", "«Deshacer» tras restaurar recupera los datos anteriores")
        r.expect(rs.localBackupDirectory == nil && rs.backupFolderURL == nil && !rs.backUpNow(),
                 "En modo de prueba las copias no escriben en disco")

        s.data.appearance = .dark
        s.resetAll()
        r.expect(s.data.events.isEmpty && s.data.sessions.isEmpty && s.data.appearance == .dark && s.activeSession == nil,
                 "«Borrar todos los datos» vacía todo pero respeta el tema")

        dataSafetyChecks(r)
        formatVersionChecks(r)
    }

    /// Tus datos de ejemplo en JSON con un elemento cambiado (para simular uno ilegible).
    static func jsonBreaking(_ data: AppData, field: String, index: Int? = nil, key: String? = nil,
                             set: String, to value: Any) -> Data {
        let raw = (try? JSONEncoder().encode(data)) ?? Data()
        guard var object = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any] else { return raw }
        if let index, var list = object[field] as? [[String: Any]] {
            list[index][set] = value
            object[field] = list
        } else if let key, var dict = object[field] as? [String: [String: Any]] {
            dict[key]?[set] = value
            object[field] = dict
        }
        return (try? JSONSerialization.data(withJSONObject: object)) ?? raw
    }

    /// A4 · Arranque seguro y lectura tolerante.
    private static func dataSafetyChecks(_ r: DiagnosticRecorder) {
        var base = AppData()
        base.seeded = true
        base.onboarded = true
        base.reminders = ["Uno", "Dos", "Tres"].map { ReminderItem(title: $0) }
        base.habits = [Habit(name: "Leer"), Habit(name: "Correr")]
        base.days = [DayKey.of(today): DayNote(), DayKey.of(today.adding(days: -1)): DayNote()]

        // Un elemento ilegible (un valor de enum desconocido) no vacía su lista.
        let broken = jsonBreaking(base, field: "reminders", index: 1, set: "bucket", to: "desconocido")
        let lossy = AppData.decodeReporting(broken)
        r.equal(lossy?.0.reminders.map(\.title), ["Uno", "Tres"], "Un elemento ilegible se descarta sin vaciar su lista")
        r.equal(lossy?.1.dropped, ["reminders": 1], "El elemento descartado se registra por tipo")
        r.equal(lossy?.0.habits.count, 2, "Las demás listas se leen enteras")
        let brokenDay = jsonBreaking(base, field: "days", key: DayKey.of(today), set: "water", to: "mucha")
        r.equal(AppData.decodeReporting(brokenDay).map { ($0.0.days.count, $0.1.total) }.map { "\($0.0)/\($0.1)" }, "1/1",
                "En los diccionarios (días, semanas…) también se descarta solo el ilegible")
        nestedLossyChecks(r)
        r.equal(DataTexts.droppedItems(1), "No se pudo abrir 1 elemento. El resto de tus datos está bien.", "El aviso va en singular con 1")
        recoveryTextChecks(r)
        r.expect(DataTexts.droppedItems(3).hasPrefix("No se pudieron abrir 3 elementos"), "Y en plural con varios")

        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("lifeos-arranque-\(UUID().uuidString)")
        let copies = dir.appendingPathComponent("Copias")
        let file = dir.appendingPathComponent("ritmo.json")
        defer { try? fm.removeItem(at: dir) }
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        // Sin archivo: instalación nueva, con datos de ejemplo.
        let fresh = DataLoad.load(fileURL: file, backupDir: copies)
        r.expect(fresh.problem == nil && fresh.data == nil && AppStore.startingData(for: fresh).seed,
                 "Sin archivo (instalación nueva) se ponen los datos de ejemplo")

        // Archivo dañado: se aparta a Copias sin borrarlo y no se siembra encima.
        let damaged = Data(#"{"userName":"Ana","habits":[{"na"#.utf8)
        try? damaged.write(to: file)
        let bad = DataLoad.load(fileURL: file, backupDir: copies, now: today)
        if case .unreadable(let url) = bad.problem {
            r.equal(url.lastPathComponent, "\(DataLoad.unreadablePrefix)\(DayKey.of(today)).json",
                    "Un archivo dañado se aparta a Copias con nombre propio")
            r.equal(try? Data(contentsOf: url), damaged, "El archivo apartado conserva el contenido original")
        } else {
            r.expect(false, "Un archivo dañado se aparta a Copias con nombre propio", "\(String(describing: bad.problem))")
        }
        r.expect(!fm.fileExists(atPath: file.path), "El archivo dañado ya no está donde se escribe")
        let start = AppStore.startingData(for: bad)
        r.expect(!start.seed && start.data.habits.isEmpty && start.data.reminders.isEmpty && start.data.seeded,
                 "Con el archivo dañado no se siembran datos de ejemplo encima")
        try? damaged.write(to: file)
        let again = DataLoad.load(fileURL: file, backupDir: copies, now: today)
        let setAside = (try? fm.contentsOfDirectory(atPath: copies.path))?.filter { $0.hasPrefix(DataLoad.unreadablePrefix) } ?? []
        r.expect(again.problem != nil && setAside.count == 2, "Un segundo archivo dañado el mismo día no pisa el primero",
                 "\(setAside)")
        // La rotación de copias diarias no lo borra.
        for back in 0..<4 {
            try? Backup.write(Data("{}".utf8), to: copies, keep: 2, includeLatest: false, now: today.adding(days: -back))
        }
        let afterRotation = (try? fm.contentsOfDirectory(atPath: copies.path))?.filter { $0.hasPrefix(DataLoad.unreadablePrefix) } ?? []
        r.equal(afterRotation.count, 2, "La rotación de copias diarias no borra los archivos apartados")

        // B1 · Con el archivo dañado sin resolver no se escribe ritmo.json (si no, al reabrir
        // la app arrancaría vacía y sin avisar).
        let app = dir.appendingPathComponent("app-\(UUID().uuidString)")
        try? fm.createDirectory(at: app, withIntermediateDirectories: true)
        try? damaged.write(to: app.appendingPathComponent("ritmo.json"))
        let opened = AppStore(storage: .directory(app))
        r.expect(opened.dataProblem != nil && opened.data.habits.isEmpty && opened.data.reminders.isEmpty,
                 "Al abrir un archivo dañado la app no siembra datos de ejemplo")
        opened.data.userName = "Sin decidir"
        opened.saveNow()
        r.expect(!fm.fileExists(atPath: app.appendingPathComponent("ritmo.json").path),
                 "Con el problema sin resolver no se escribe un ritmo.json vacío (al salir de la app tampoco)")
        try? damaged.write(to: app.appendingPathComponent("ritmo.json"))
        let again2 = AppStore(storage: .directory(app))
        again2.resolveDataProblemStartingFresh()
        r.expect(again2.dataProblem == nil && fm.fileExists(atPath: app.appendingPathComponent("ritmo.json").path),
                 "Al resolverlo ya se guarda con normalidad")
        r.expect(!AppStore.widgetsMayChange(problem: .unreadable(setAside: app)) && AppStore.widgetsMayChange(problem: nil),
                 "Con el problema sin resolver no se tocan los widgets (ni sus marcas pendientes)")

        // Archivo que no se puede leer (aquí, una carpeta con su nombre): se deja en su sitio.
        try? fm.createDirectory(at: file, withIntermediateDirectories: true)
        let locked = DataLoad.load(fileURL: file, backupDir: copies)
        r.expect(locked.problem == .locked && fm.fileExists(atPath: file.path) && !AppStore.startingData(for: locked).seed,
                 "Si el archivo no se puede leer, se deja donde está y no se siembra")
        try? fm.removeItem(at: file)

        // Archivo con un elemento ilegible: se abre, y el original va a Copias antes de reescribirlo.
        try? broken.write(to: file)
        let partial = DataLoad.load(fileURL: file, backupDir: copies, now: today)
        r.expect(partial.problem == nil && partial.data?.reminders.count == 2 && partial.droppedTotal == 1,
                 "Un archivo con un elemento ilegible se abre con el resto de datos")
        r.expect(partial.keptOriginal.flatMap { try? Data(contentsOf: $0) } == broken,
                 "Antes de reescribirlo se guarda el original en Copias")
        r.expect(!AppStore.startingData(for: partial).seed, "Y no se siembran datos de ejemplo")
    }

    /// I4 · Un dato ilegible dentro de un elemento no se lleva el elemento entero,
    /// y los campos sueltos ilegibles se apuntan.
    private static func nestedLossyChecks(_ r: DiagnosticRecorder) {
        func decode(_ json: String) -> (AppData, DecodeLog)? { AppData.decodeReporting(Data(json.utf8)) }
        let id = { UUID().uuidString }
        let habit = #"{"habits":[{"id":"\#(id())","name":"Leer","icon":"book","colorIndex":0,"kind":"check","target":1,"weekdays":[1,2],"log":{"2026-12-19":1,"2026-12-20":"mucho","2026-12-21":1},"createdAt":0}]}"#
        let h = decode(habit)
        r.expect(h?.0.habits.first?.log == ["2026-12-19": 1, "2026-12-21": 1] && h?.1.dropped == ["habits": 1],
                 "Un día ilegible en el historial de un hábito no borra el hábito ni el resto del historial",
                 "\(h?.0.habits.first?.log ?? [:]) \(h?.1.dropped ?? [:])")
        let set = #"{"reps":5,"weight":50,"seconds":0,"done":true,"isWarmup":false,"id":"\#(id())"}"#
        let badSet = #"{"reps":"cinco","weight":50,"seconds":0,"done":true,"isWarmup":false,"id":"\#(id())"}"#
        let session = #"{"sessions":[{"id":"\#(id())","name":"Pierna","start":0,"exercises":[{"id":"\#(id())","exerciseID":"squat","sets":[\#(set),\#(badSet),\#(set)],"restSeconds":90,"note":""}]}]}"#
        let w = decode(session)
        r.expect(w?.0.sessions.count == 1 && w?.0.sessions.first?.exercises.first?.sets.count == 2 && w?.1.total == 1,
                 "Una serie ilegible no borra el entreno: se pierde solo esa serie")
        let routine = #"{"routines":[{"id":"\#(id())","name":"Mañana","icon":"sun","colorIndex":0,"time":0,"weekdays":[1],"steps":[{"id":"\#(id())","title":"Agua","minutes":1},{"title":5}],"isActive":true,"log":{"2026-12-20":["\#(id())"],"2026-12-21":["no-es-un-uuid"]},"notify":true}]}"#
        let ro = decode(routine)
        r.expect(ro?.0.routines.first?.steps.count == 1 && ro?.0.routines.first?.log.count == 1 && ro?.1.total == 2,
                 "En las rutinas, un paso o un día ilegible no borra la rutina")
        let challenge = #"{"challenges":[{"id":"\#(id())","length":"d7","title":"Reto","rules":[],"startDate":0,"completedDays":["2026-12-20",7],"failed":false}]}"#
        let ch = decode(challenge)
        r.expect(ch?.0.challenges.first?.completedDays == ["2026-12-20"] && ch?.1.total == 1,
                 "En los retos, un día ilegible no borra el reto", "\(ch?.1.errors ?? [])")
        let template = #"{"templates":[{"id":"\#(id())","name":"Torso","emoji":"💪","exercises":[{"id":"\#(id())","exerciseID":"bench","sets":3,"reps":10,"seconds":40,"weight":0,"restSeconds":90},{"exerciseID":7}],"weekdays":[],"notes":""}]}"#
        r.expect(decode(template).map { $0.0.templates.first?.exercises.count == 1 && $0.1.total == 1 } == true,
                 "En las plantillas, un ejercicio ilegible no borra la plantilla")
        let usage = #"{"usage":{"2026-12-21":{"apps":[{"id":"notas","name":"Notas","seconds":60,"pickups":0,"notifications":0,"suggested":"neutral"},{"id":"x","name":3}],"hourly":[],"pickups":2}}}"#
        let u = decode(usage)
        r.expect(u?.0.usage["2026-12-21"]?.pickups == 2 && u?.1.total == 1,
                 "En los días de uso, una app ilegible no borra el día", "\(u?.1.errors ?? [])")
        let missing = #"{"habits":[{"id":"\#(id())","name":"Sin historial","icon":"book","colorIndex":0,"kind":"check","target":1,"weekdays":[1],"createdAt":0}]}"#
        r.equal(decode(missing)?.0.habits.first?.name, "Sin historial", "Un hábito sin historial guardado se abre con el historial vacío")

        // Campos sueltos: vuelven a su valor por defecto, pero se apuntan.
        let loose = decode(#"{"userName":"Ana","waterGoal":"ocho","appearance":9}"#)
        r.expect(loose?.0.waterGoal == 8 && loose?.0.userName == "Ana" && loose?.1.dropped == ["waterGoal": 1, "appearance": 1],
                 "Un ajuste ilegible vuelve a su valor por defecto y se apunta (así se guarda el original)",
                 "\(loose?.1.dropped ?? [:])")

        // Se guardan igual que antes: el JSON de un hábito no cambia.
        var plain = AppData()
        plain.habits = [Habit(name: "Leer", log: ["2026-12-21": 2])]
        let encoded = (try? JSONEncoder().encode(plain)).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let log = (encoded?["habits"] as? [[String: Any]])?.first?["log"] as? [String: Int]
        r.equal(log, ["2026-12-21": 2], "El historial se guarda con el mismo formato de siempre")
    }

    /// Los textos aprobados de los avisos, con fechas y recuentos reales.
    private static func recoveryTextChecks(_ r: DiagnosticRecorder) {
        let copy = Calendar.app.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 21, minute: 14))!
        let crash = Calendar.app.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 9, minute: 2))!
        r.equal(DataTexts.recoveryBackupDetail(date: copy, events: 34, habits: 6, sessions: 52),
                "Copia del 20 dic a las 21:14 · 34 eventos, 6 hábitos, 52 entrenos. Se pierde lo que cambiaste después.",
                "La opción de restaurar dice la fecha y lo que tiene la copia")
        r.equal(DataTexts.contents(events: 1, habits: 1, sessions: 1), "1 evento, 1 hábito, 1 entreno", "Los recuentos van en singular con 1")
        r.equal(DataTexts.recoveryBackupSpoken(date: copy, events: 34, habits: 6, sessions: 52, mostRecent: true),
                "Restaurar la última copia, del 20 de diciembre a las 21:14. 34 eventos, 6 hábitos y 52 entrenos. La más reciente.",
                "VoiceOver lee cada opción como un solo botón")
        r.equal(DataTexts.recoveryAccountDetail(lastSync: copy, now: copy.addingTimeInterval(2 * 3600)),
                "Sincronizado por última vez hace 2 horas", "La opción de tu cuenta dice cuándo se sincronizó")
        r.expect(AppStore.accountIsMoreRecent(backup: copy, lastSync: copy.addingTimeInterval(60))
                 && !AppStore.accountIsMoreRecent(backup: copy, lastSync: copy.addingTimeInterval(-60))
                 && !AppStore.accountIsMoreRecent(backup: copy, lastSync: nil)
                 && AppStore.accountIsMoreRecent(backup: nil, lastSync: copy),
                 "La opción principal es la más reciente entre la última copia y tu cuenta")
        var incident = DataIncident(date: crash, setAsideName: "LifeOS-no-se-pudo-abrir-2026-12-21.json", resolution: .restored(backupDate: copy))
        r.equal(DataTexts.incidentStatus(incident),
                "No se pudieron abrir el 21 dic 09:02 · guardados aparte en Copias como LifeOS-no-se-pudo-abrir-2026-12-21.json · restaurada la copia del 20 dic 21:14",
                "Diagnóstico cuenta qué pasó y cómo se resolvió")
        incident.resolution = .downloaded
        let downloaded = DataTexts.incidentStatus(incident)
        incident.resolution = .startedFresh
        r.expect(downloaded.hasSuffix(" · descargados de tu cuenta") && DataTexts.incidentStatus(incident).hasSuffix(" · empezado de cero"),
                 "También si se descargó de tu cuenta o se empezó de cero")
        r.equal(DataTexts.dropStatus(DropReport(date: crash, counts: ["reminders": 2, "sessions": 1], keptOriginal: true)),
                "Se leen bien · 3 elementos omitidos el 21 dic (2 recordatorios, 1 entreno) · original guardado en Copias",
                "Diagnóstico dice qué elementos se omitieron, por tipo")
        let s = fresh()
        s.recordLoad(DataLoadOutcome(data: AppData(), dropped: ["reminders": 1], keptOriginal: URL(fileURLWithPath: "/x")), now: crash)
        r.equal(s.dropReport, DropReport(date: crash, counts: ["reminders": 1], keptOriginal: true), "Los elementos omitidos se apuntan al abrir")
        s.pendingDataNotice = DataTexts.droppedItems(1)
        s.showPendingDataNotice()
        r.expect(s.toast?.icon == "exclamationmark.circle" && s.pendingDataNotice == nil,
                 "El aviso de elementos omitidos sale una vez, con su icono")
    }

    /// A5 · Versión del formato guardado.
    private static func formatVersionChecks(_ r: DiagnosticRecorder) {
        // Archivo antiguo, sin versión: se entiende como versión 1 y se lee entero.
        let legacy = Data(#"{"userName":"Ana","seeded":true,"habits":[{"id":"7D3C2B3A-1111-4222-8333-944455556666","name":"Leer","icon":"book.fill","colorIndex":0,"kind":"check","target":1,"weekdays":[1,2,3,4,5,6,7],"log":{},"createdAt":0}]}"#.utf8)
        r.equal(AppData.formatVersion(of: legacy), 1, "Un archivo antiguo sin versión cuenta como versión 1")
        let legacyData = AppData.decodeReporting(legacy)
        r.expect(legacyData?.0.userName == "Ana" && legacyData?.1.total == 0,
                 "Un archivo antiguo sin versión se abre sin perder nada",
                 "\(legacyData?.1.errors ?? ["no se abrió"])")

        // Archivo de la versión actual.
        var d = AppData()
        d.userName = "Ana"
        d.habits = [Habit(name: "Leer")]
        let current = (try? JSONEncoder().encode(d)) ?? Data()
        r.equal(AppData.formatVersion(of: current), AppData.currentFormatVersion, "Al guardar se escribe la versión del formato")
        r.equal(AppData.decodeReporting(current)?.0.habits.map(\.name), ["Leer"], "Un archivo de la versión actual se abre entero")

        // Lo que se sube lleva la versión del formato y la de la app; la de la app no cambia la huella.
        let withApp = SyncService.payload(d, appVersion: "3.2")
        let info = withApp.map(SyncService.formatInfo)
        r.expect(info?.format == AppData.currentFormatVersion && info?.app == "3.2",
                 "Lo que se sube lleva la versión del formato y la de la app")
        r.equal(withApp.map(SyncService.digest), SyncService.payload(d).map(SyncService.digest),
                "La versión de la app no cuenta como cambio de tus datos")
        // B2 · La huella que guardaba la versión anterior (sin formatVersion ni appVersion) sigue valiendo.
        r.equal(withApp.map(SyncService.digest), mainStyleDigest(d),
                "La huella guardada por la versión anterior coincide con la de ahora")

        // I5 · Una copia de una versión más nueva no se restaura (se perderían datos).
        let newerBackup = versioned(d, format: AppData.currentFormatVersion + 1, app: "9.0")
        let newerFile = FileManager.default.temporaryDirectory.appendingPathComponent("lifeos-copia-nueva-\(UUID().uuidString).json")
        try? newerBackup.write(to: newerFile)
        defer { try? FileManager.default.removeItem(at: newerFile) }
        let read = fresh().readBackupResult(at: newerFile)
        var isNewer = false
        if case .newerVersion = read { isNewer = true }
        r.expect(isNewer && Backup.decode(newerBackup) == nil && Backup.decode(current)?.userName == "Ana",
                 "Una copia de una versión más nueva no se restaura y pide actualizar Life OS")

        // Un archivo local de una versión más nueva se abre, y el original queda en Copias.
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("lifeos-version-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: dir) }
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("ritmo.json")
        let newer = versioned(d, format: AppData.currentFormatVersion + 1, app: "9.0")
        try? newer.write(to: file)
        let outcome = DataLoad.load(fileURL: file, backupDir: dir.appendingPathComponent("Copias"), now: today)
        r.expect(outcome.problem == nil && outcome.data?.userName == "Ana"
                 && outcome.keptOriginal.flatMap { try? Data(contentsOf: $0) } == newer,
                 "Un archivo de una versión más nueva se abre y el original queda en Copias")
    }

    /// Huella calculada como la versión anterior de la app (en `main` antes de A5):
    /// sus datos no llevaban `formatVersion` ni `appVersion`.
    static func mainStyleDigest(_ data: AppData) -> String? {
        guard let raw = SyncService.payload(data),
              var object = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any] else { return nil }
        object.removeValue(forKey: AppData.formatVersionKey)
        object.removeValue(forKey: SyncService.appVersionKey)
        return (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])).map(SyncService.digest)
    }

    /// `data` en JSON con otra versión del formato (y de la app que lo subió).
    static func versioned(_ data: AppData, format: Int, app: String?) -> Data {
        let raw = SyncService.payload(data, appVersion: app) ?? Data()
        guard var object = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any] else { return raw }
        object[AppData.formatVersionKey] = format
        return (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? raw
    }

    // MARK: Sincronización (red simulada)

    nonisolated static let syncUser = "11111111-aaaa-4bbb-8ccc-000000000001"
    nonisolated static let otherUser = "22222222-aaaa-4bbb-8ccc-000000000002"

    /// Almacén en memoria que sincroniza con `transport` como si hubiera sesión.
    static func syncStore(_ transport: SyncTransport, user: String = syncUser, directory: URL? = nil) -> AppStore {
        let s = directory.map { AppStore(storage: .directory($0)) } ?? fresh()
        let account = AuthService.Account(userID: user, email: nil, provider: "email", accessToken: "token",
                                          refreshToken: "refresh", expiresAt: .distantFuture)
        s.syncEnvironment = SyncEnvironment(transport: transport, ledger: .inMemory(), isSignedIn: { true },
                                            account: { account }, device: "Diagnóstico", appVersion: "3.2",
                                            autoSync: false)
        return s
    }

    /// Fila de `user_data` tal como la devuelve Supabase.
    static func row(user: String, _ data: AppData, stamp: String) -> [String: Any] {
        let object = SyncService.payload(data).flatMap { try? JSONSerialization.jsonObject(with: $0) } ?? [:]
        return ["user_id": user, "data": object, "updated_at": stamp]
    }

    private static func syncChecks(_ r: DiagnosticRecorder) async {
        await automaticChangeChecks(r)
        await conflictChecks(r)
        await autoSyncChecks(r)
        await snapshotChecks(r)
        await ownRowChecks(r)
        await concurrentEditChecks(r)
        await recoveryChecks(r)
        await newerAccountChecks(r)
    }

    /// Lo que cambia la app sola (pasar «Mañana» a «Hoy», Salud, enlaces con el iPhone…)
    /// no cuenta como cambio tuyo: por sí solo no se sube ni pisa tu cuenta.
    private static func automaticChangeChecks(_ r: DiagnosticRecorder) async {
        // Un iPhone que llevaba días sin abrirse: al abrir solo pasa «Mañana» a «Hoy».
        let old = FakeSyncTransport()
        let o = syncStore(old)
        var base = AppData()
        base.userName = "Base"
        base.reminders = [ReminderItem(title: "Llamar", bucket: .tomorrow, dueDate: today.adding(days: -2))]
        o.data = base
        old.setRemote(base, stamp: "s0")
        let ledger = o.syncEnvironment!.ledger
        ledger.user = syncUser
        ledger.stamp = "s0"
        ledger.digest = SyncService.payload(base).map(SyncService.digest)
        ledger.dirty = false
        var newer = base
        newer.userName = "Desde otro iPhone"
        newer.reminders[0].title = "Llamar a Ana"
        old.setRemote(newer, stamp: "s1")
        let edits = ledger.userEdits
        o.rollOverReminders()
        r.expect(o.data.reminders.first?.bucket == .today && !ledger.dirty && ledger.userEdits == edits,
                 "Pasar «Mañana» a «Hoy» al abrir la app no cuenta como cambio tuyo")
        o.data.health = HealthSnapshot(days: [HealthDay(date: today, sleepMinutes: 400)])
        r.expect(!ledger.dirty, "Un refresco de Salud tampoco, aunque haya cambios automáticos sin subir")
        await o.syncNow()
        r.expect(old.uploads.isEmpty && old.remote?.stamp == "s1",
                 "Un iPhone viejo que al abrirse solo pasa «Mañana» a «Hoy» no pisa tu cuenta", "subidas \(old.uploads.count)")
        r.expect(o.data.userName == "Desde otro iPhone" && o.data.reminders.first?.title == "Llamar a Ana",
                 "Se baja lo de tu cuenta", o.data.userName)
        r.expect(o.data.reminders.first?.bucket == .today && o.syncState.conflict == nil,
                 "Y el paso de «Mañana» a «Hoy» se vuelve a aplicar encima, sin preguntar nada")

        // Un cambio automático durante la subida no obliga a subir otra vez.
        let up = FakeSyncTransport()
        let u = syncedStore(up)
        u.data.userName = "Cambio tuyo"
        up.duringUpload = { u.automaticChange { u.data.waterGoal = 9 } }
        await u.syncNow()
        r.expect(up.uploads.count == 1 && u.syncEnvironment?.ledger.dirty == false,
                 "Un cambio automático durante la subida no cuenta como cambio pendiente", "subidas \(up.uploads.count)")

        // Calendario y Recordatorios del iPhone: enlazar no cuenta, lo que traes sí.
        let dev = FakeSyncTransport()
        let d = syncedStore(dev)
        d.data.events = [CalendarEvent(title: "Cita", start: today, end: today.adding(days: 1))]
        d.syncEnvironment?.ledger.dirty = false
        d.applyDevice { $0.events[0].externalKey = "cal-1" }
        r.expect(d.syncEnvironment?.ledger.dirty == false, "Enlazar un evento con el Calendario del iPhone no cuenta como cambio tuyo")
        d.applyDevice { $0.events[0].title = "Cita con Ana" }
        r.expect(d.syncEnvironment?.ledger.dirty == true, "Lo que cambias en el Calendario del iPhone sí cuenta como cambio tuyo")

        // Al bajar se conservan los apuntes de este dispositivo.
        var local = AppData()
        let gym = WorkoutSession(name: "Pierna", start: today, exercises: [])
        var savedGym = gym
        savedGym.savedToHealth = true
        local.sessions = [savedGym]
        let event = CalendarEvent(title: "Cita", start: today, end: today, externalKey: "cal-1")
        local.events = [event]
        var remote = AppData()
        var pendingGym = gym
        pendingGym.savedToHealth = false
        remote.sessions = [pendingGym]
        var unlinked = event
        unlinked.externalKey = nil
        remote.events = [unlinked]
        let kept = AppStore.keepingAutomaticState(of: local, in: remote)
        r.expect(kept.sessions.first?.savedToHealth == true && kept.events.first?.externalKey == "cal-1",
                 "Al bajar se conserva qué entrenos ya están en Salud y los enlaces con el Calendario (no se duplican)")

        // Cuándo empezaron los cambios sin subir.
        let since = FakeSyncTransport()
        let sc = syncedStore(since)
        sc.data.userName = "Primero"
        let first = sc.syncEnvironment?.ledger.unsyncedSince
        try? await Task.sleep(nanoseconds: 2_000_000)
        sc.data.userName = "Segundo"
        r.expect(first != nil && sc.syncEnvironment?.ledger.unsyncedSince == first,
                 "Se recuerda la hora del primer cambio sin subir")
        await sc.syncNow()
        r.expect(sc.syncEnvironment?.ledger.unsyncedSince == nil, "Y se olvida al subirlo")
    }

    /// Regla «Preguntar» · Cambios tuyos sin subir y tu cuenta cambió desde otro dispositivo.
    private static func conflictChecks(_ r: DiagnosticRecorder) async {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("lifeos-conflicto-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: dir) }
        func copies(_ prefix: String, _ base: URL) -> [URL] { Backup.snapshots(prefix: prefix, in: base.appendingPathComponent("Copias")) }
        func name(_ payload: Data?) -> String? {
            payload.flatMap { SyncService.merged(remote: $0, keepingDeviceFieldsOf: AppData()) }?.userName
        }
        func savedName(_ url: URL?) -> String? {
            url.flatMap { try? Data(contentsOf: $0) }.flatMap { AppData.decodeReporting($0, dateStrategy: .iso8601)?.0.userName }
        }
        let cal = Calendar.app
        let saved1105 = cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 11, minute: 5))!
        func conflicted(_ sub: String) -> (AppStore, FakeSyncTransport, URL) {
            let base = dir.appendingPathComponent(sub)
            let fake = FakeSyncTransport()
            let s = syncedStore(fake, directory: base)
            s.data.userName = "Cambio aquí"
            var other = AppData()
            other.userName = "Desde el iPad"
            other.habits = [Habit(name: "Correr"), Habit(name: "Leer")]
            fake.setRemote(other, stamp: "s1", device: "iPad de prueba")
            fake.remote?.updatedAt = saved1105
            return (s, fake, base)
        }

        // Un conflicto real pausa y no toca ni tu cuenta ni los datos de aquí.
        let (s, fake, base) = conflicted("pausa")
        let ledger = s.syncEnvironment!.ledger
        let accountBefore = fake.remote?.payload
        await s.syncNow()
        r.expect(fake.uploads.isEmpty && fake.remote?.payload == accountBefore && fake.remote?.stamp == "s1",
                 "Con cambios aquí y en tu cuenta no se sube nada: tu cuenta queda igual", "subidas \(fake.uploads.count)")
        r.equal(s.data.userName, "Cambio aquí", "Ni se baja: tus datos de aquí siguen igual")
        r.expect(s.syncState.conflict?.remoteStamp == "s1" && s.syncState.conflict?.remoteDevice == "iPad de prueba"
                 && s.syncState.error == nil && s.showsSyncConflictCard,
                 "La sincronización queda en pausa y Inicio pregunta qué versión conservar")
        r.expect(copies(Backup.discardedAccountPrefix, base).isEmpty && copies(Backup.discardedDevicePrefix, base).isEmpty
                 && copies(Backup.beforeSyncPrefix, base).isEmpty,
                 "Hasta que eliges no se guarda ni se sustituye nada")
        let since = s.syncState.conflict?.since
        s.data.userName = "Sigo usando la app"
        await s.syncNow()
        r.expect(fake.uploads.isEmpty && s.data.userName == "Sigo usando la app" && s.syncState.conflict?.since == since
                 && ledger.dirty,
                 "Mientras no eliges puedes seguir usando la app: se guarda aquí y la pregunta sigue pendiente")
        s.syncState.conflict = nil
        s.restoreSyncPause()
        r.expect(s.syncState.conflict?.remoteStamp == "s1" && ledger.conflictPayload == accountBefore,
                 "La pregunta se recuerda al volver a abrir la app")
        let v = s.syncConflictVersions()
        r.expect(v?.thisDevice.habits == 1 && v?.account.habits == 2 && v?.account.device == "iPad de prueba"
                 && v?.thisDevice.date != nil && v?.thisDevice.date == ledger.unsyncedSince,
                 "La pregunta enseña las dos versiones: primer cambio sin subir, dispositivo y lo que tiene cada una")
        s.syncState.paused = SyncPause(remoteFormat: 9, remoteApp: "9.0")
        r.expect(!s.showsSyncConflictCard, "Si además hay que actualizar Life OS, solo se muestra «Actualiza Life OS»")
        s.syncState.paused = nil

        // Textos con fechas reales.
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 11, minute: 7))!
        let at1042 = cal.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 10, minute: 42))!
        let yesterday2210 = cal.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 22, minute: 10))!
        let dec18 = cal.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 9, minute: 30))!
        r.expect(DataTexts.dayAtTime(at1042, now: now) == "hoy a las 10:42" && DataTexts.dayAtTime(yesterday2210, now: now) == "ayer a las 22:10"
                 && DataTexts.dayAtTime(dec18, now: now) == "el 18 dic a las 9:30",
                 "Las horas se dicen «hoy a las 10:42», «ayer a las 22:10», «el 18 dic a las 9:30»")
        r.equal(DataTexts.conflictThisDeviceWhen(at1042, now: now), "Cambios desde hoy a las 10:42", "«Este iPhone» dice desde cuándo hay cambios")
        r.equal(DataTexts.conflictAccountWhen(device: "iPhone de Iker", date: saved1105, thisDevice: "iPhone 15", now: now),
                "Guardada desde iPhone de Iker hoy a las 11:05", "«Tu cuenta» dice desde qué dispositivo y cuándo se guardó")
        r.equal(DataTexts.conflictAccountWhen(device: "iPhone de Iker", date: saved1105, thisDevice: "iPhone de Iker", now: now),
                "Guardada desde otro dispositivo (iPhone de Iker) hoy a las 11:05",
                "Si el otro dispositivo se llama igual que este, dice «otro dispositivo»")
        r.equal(DataTexts.conflictSpoken(keep: DataTexts.conflictKeepThisDevice, when: "Cambios desde hoy a las 10:42",
                                         events: 34, habits: 6, sessions: 52),
                "Quedarme con la de este iPhone. Cambios desde hoy a las 10:42. 34 eventos, 6 hábitos y 52 entrenos.",
                "VoiceOver lee cada versión como un solo botón")
        r.equal(DataTexts.conflictConfirmThisDeviceMessage(device: "iPhone de Iker", date: saved1105, now: now),
                "Tu cuenta y tus otros dispositivos pasarán a tener los datos de este iPhone. La versión de tu cuenta (iPhone de Iker, hoy a las 11:05) se guarda en Copias.",
                "La confirmación de «Este iPhone» dice qué versión de tu cuenta se guarda")
        r.equal(DataTexts.conflictConfirmAccountMessage(since: at1042, now: now),
                "Este iPhone pasará a tener los datos de tu cuenta. Lo que cambiaste aquí desde hoy a las 10:42 se guarda en Copias.",
                "La confirmación de «Tu cuenta» dice desde cuándo son los cambios que se guardan")
        r.equal(DataTexts.conflictStatus(SyncConflict(remoteStamp: "x", remoteDevice: "iPhone de Iker", remoteDate: saved1105,
                                                      localSince: at1042, since: now)),
                "En pausa desde el 21 dic 11:07: cambios en este iPhone (desde 10:42) y en tu cuenta (iPhone de Iker, 11:05)",
                "Diagnóstico dice que la sincronización espera a que elijas")
        r.equal(DataTexts.conflictOutcomeStatus(SyncConflictOutcome(date: cal.date(bySettingHour: 11, minute: 20, second: 0, of: now)!,
                                                                    choice: .thisDevice,
                                                                    copyName: "LifeOS-descartada-cuenta-2026-12-21-1105.json")),
                "Sincronizado · el 21 dic 11:20 elegiste la versión de este iPhone; la otra está en Copias como LifeOS-descartada-cuenta-2026-12-21-1105.json",
                "Después, Diagnóstico dice qué elegiste y dónde está la otra")

        // Si tu cuenta vuelve a cambiar mientras esperas, se pregunta por la más reciente.
        var third = AppData()
        third.userName = "Otra vez desde el iPad"
        fake.setRemote(third, stamp: "s2", device: "iPad de prueba")
        fake.remote?.updatedAt = saved1105
        await s.syncNow()
        r.expect(s.syncState.conflict?.remoteStamp == "s2" && s.syncState.conflict?.since == since && fake.uploads.isEmpty,
                 "Si tu cuenta vuelve a cambiar mientras esperas, la pregunta enseña su versión más reciente")

        // Al elegir, si tu cuenta cambió desde que se hizo la pregunta, no se aplica nada.
        var fourth = AppData()
        fourth.userName = "Justo ahora desde el iPad"
        fake.setRemote(fourth, stamp: "s3", device: "iPad de prueba")
        fake.remote?.updatedAt = saved1105
        let changed = await s.resolveSyncConflict(keeping: .thisDevice)
        r.expect(changed == .accountChanged && fake.uploads.isEmpty && s.syncState.conflict?.remoteStamp == "s3"
                 && copies(Backup.discardedAccountPrefix, base).isEmpty,
                 "Si tu cuenta cambia justo al elegir, no se aplica nada y la pregunta enseña la versión nueva")

        // Sin conexión al elegir «Este iPhone»: no se cambia nada.
        fake.uploadFailures = 1
        let offline = await s.resolveSyncConflict(keeping: .thisDevice)
        r.expect(offline == .failed(DataTexts.conflictOffline) && fake.remote?.stamp == "s3" && fake.uploads.isEmpty
                 && ledger.stamp == "s0" && s.syncState.conflict != nil && s.data.userName == "Sigo usando la app",
                 "Sin conexión, «Este iPhone» no cambia nada: tu cuenta, la marca y la pregunta siguen igual")

        // «Este iPhone»: tu cuenta va a Copias y se sube lo de aquí.
        let accountNow = fake.remote?.payload
        let keepHere = await s.resolveSyncConflict(keeping: .thisDevice)
        let kept = copies(Backup.discardedAccountPrefix, base)
        r.expect(keepHere == .done && kept.contains { $0.lastPathComponent.hasPrefix("LifeOS-descartada-cuenta-2026-12-21-1105") }
                 && kept.contains { (try? Data(contentsOf: $0)) == accountNow },
                 "«Este iPhone»: antes se guarda tu cuenta en Copias como LifeOS-descartada-cuenta-AAAA-MM-DD-HHMM.json",
                 "\(kept.map(\.lastPathComponent))")
        r.expect(name(fake.uploads.last) == "Sigo usando la app" && fake.uploads.count == 1 && s.syncState.conflict == nil
                 && !ledger.dirty && ledger.conflictPayload == nil && ledger.stamp == fake.remote?.stamp,
                 "Y se sube lo de este iPhone, con lo que cambiaste mientras esperabas")
        r.expect(ledger.conflictOutcome?.choice == .thisDevice
                 && kept.map(\.lastPathComponent).contains(ledger.conflictOutcome?.copyName ?? "-")
                 && s.toast?.message == DataTexts.conflictKeptThisDevice,
                 "Se avisa «Te has quedado con la de este iPhone» y Diagnóstico recuerda la elección y la copia")

        // «Tu cuenta»: lo de aquí va a Copias y se aplica la versión de tu cuenta.
        let (a, af, abase) = conflicted("cuenta")
        await a.syncNow()
        af.failures = 1
        let offlineAccount = await a.resolveSyncConflict(keeping: .account)
        r.expect(offlineAccount == .failed(DataTexts.conflictOffline) && a.data.userName == "Cambio aquí"
                 && a.syncState.conflict != nil && copies(Backup.discardedDevicePrefix, abase).isEmpty,
                 "Sin conexión, «Tu cuenta» no cambia nada (ni guarda copias a medias)")
        let keepAccount = await a.resolveSyncConflict(keeping: .account)
        let savedHere = copies(Backup.discardedDevicePrefix, abase)
        r.expect(keepAccount == .done && savedHere.count == 1 && savedName(savedHere.first) == "Cambio aquí",
                 "«Tu cuenta»: antes se guarda lo de aquí en Copias como LifeOS-descartada-este-iPhone-…",
                 "\(savedHere.map(\.lastPathComponent))")
        r.expect(a.data.userName == "Desde el iPad" && a.data.habits.count == 2 && af.uploads.isEmpty
                 && a.syncState.conflict == nil && a.syncEnvironment?.ledger.dirty == false
                 && a.syncEnvironment?.ledger.stamp == "s1" && a.toast?.message == DataTexts.conflictKeptAccount,
                 "Y se aplica la versión de tu cuenta sin subir nada", a.data.userName)

        // Si la otra versión no se puede guardar en Copias, no se aplica nada.
        let (f, ff, fbase) = conflicted("sin-copias")
        await f.syncNow()
        let copiesPath = fbase.appendingPathComponent("Copias")
        try? fm.removeItem(at: copiesPath)
        try? fm.createDirectory(at: fbase, withIntermediateDirectories: true)
        fm.createFile(atPath: copiesPath.path, contents: Data())
        let failAccount = await f.resolveSyncConflict(keeping: .account)
        let failHere = await f.resolveSyncConflict(keeping: .thisDevice)
        r.expect(failAccount == .failed(DataTexts.conflictCopyFailed) && failHere == .failed(DataTexts.conflictCopyFailed)
                 && f.data.userName == "Cambio aquí" && f.syncState.conflict != nil && ff.uploads.isEmpty,
                 "Si la otra versión no se puede guardar en Copias, no se aplica nada y la pregunta sigue",
                 "\(failAccount), \(failHere), \(f.data.userName), subidas \(ff.uploads.count)")

        // Dos versiones descartadas del mismo minuto no se pisan.
        let same = dir.appendingPathComponent("mismo-minuto")
        let n1 = try? Backup.writeSnapshot(Data("{}".utf8), prefix: Backup.discardedAccountPrefix, in: same,
                                           now: saved1105, timeFormat: "HHmm")
        let n2 = try? Backup.writeSnapshot(Data("{}".utf8), prefix: Backup.discardedAccountPrefix, in: same,
                                           now: saved1105, timeFormat: "HHmm")
        r.expect(n1?.lastPathComponent == "LifeOS-descartada-cuenta-2026-12-21-1105.json"
                 && n2?.lastPathComponent == "LifeOS-descartada-cuenta-2026-12-21-1105-2.json",
                 "Dos versiones descartadas del mismo minuto tienen nombre propio",
                 "\(n1?.lastPathComponent ?? "-"), \(n2?.lastPathComponent ?? "-")")

        // Las versiones descartadas no se borran solas: ni al pasar de 10 ni con la rotación diaria.
        let kept12 = dir.appendingPathComponent("descartadas")
        for i in 0..<12 {
            try? Backup.writeSnapshot(Data("{\"n\":\(i)}".utf8), prefix: Backup.discardedAccountPrefix, in: kept12,
                                      keep: Backup.keepDiscarded, now: saved1105.addingTimeInterval(Double(i) * 60),
                                      timeFormat: "HHmm")
        }
        for back in 0..<3 {
            try? Backup.write(Data("{}".utf8), to: kept12, keep: 1, includeLatest: false, now: saved1105.adding(days: -back))
        }
        r.equal(Backup.snapshots(prefix: Backup.discardedAccountPrefix, in: kept12).count, 12,
                "Las versiones descartadas no se borran solas (ni al pasar de 10 ni con la rotación diaria)")

        // Tu cuenta cambió solo de marca (mismo contenido que se conocía): no se pregunta.
        let m = FakeSyncTransport()
        let ms = syncedStore(m)
        ms.data.userName = "Cambio"
        m.remote = m.remote.map { SyncService.Remote(payload: $0.payload, stamp: "s1", updatedAt: Date()) }
        await ms.syncNow()
        r.expect(ms.syncState.conflict == nil && name(m.uploads.last) == "Cambio",
                 "Si tu cuenta solo cambió de marca, sin otro contenido, no se pregunta y se sube")
    }

    /// A5 · Tu cuenta tiene datos de una versión más nueva de Life OS.
    private static func newerAccountChecks(_ r: DiagnosticRecorder) async {
        let fake = FakeSyncTransport()
        let s = syncedStore(fake, name: "Aquí")
        var future = AppData()
        future.userName = "Desde la versión nueva"
        let newer = versioned(future, format: AppData.currentFormatVersion + 1, app: "9.1")
        fake.remote = SyncService.Remote(payload: newer, stamp: "s9", updatedAt: Date())
        s.data.userName = "Cambio aquí"
        await s.syncNow()
        r.expect(fake.uploads.isEmpty, "Con datos más nuevos en tu cuenta no se sube nada encima")
        r.equal(s.data.userName, "Cambio aquí", "Ni se bajan: tus datos de aquí siguen igual")
        r.expect(s.syncState.paused?.remoteFormat == AppData.currentFormatVersion + 1 && s.syncState.paused?.remoteApp == "9.1",
                 "La sincronización queda en pausa con la versión de tu cuenta")
        let since = s.syncState.paused?.since
        await s.syncNow()
        r.expect(since != nil && s.syncState.paused?.since == since, "Al volver a comprobar se conserva desde cuándo está en pausa")
        r.expect(s.syncEnvironment?.ledger.pause != nil && s.syncEnvironment?.ledger.dirty == true,
                 "La pausa se recuerda y lo hecho aquí queda pendiente de subir")
        let t = Calendar.app.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 9, minute: 2))!
        r.equal(DataTexts.pauseStatus(SyncPause(remoteFormat: 2, remoteApp: "3.4", since: t), localApp: "3.2"),
                "En pausa desde el 21 dic 09:02: tu cuenta tiene datos de Life OS 3.4 (aquí 3.2)",
                "Diagnóstico dice desde cuándo está en pausa y qué versión hay en tu cuenta")
        r.equal(DataTexts.pauseStatus(SyncPause(remoteFormat: 2, remoteApp: nil, since: t), localApp: "3.2"),
                "En pausa desde el 21 dic 09:02: tu cuenta tiene datos de una versión más nueva",
                "Y si no se sabe la versión, lo dice sin ella")

        let now = Date()
        r.expect(s.showsSyncPauseCard(now: now), "Inicio muestra la tarjeta «Sincronización en pausa»")
        s.hideSyncPauseCard(now: now)
        r.expect(!s.showsSyncPauseCard(now: now.addingTimeInterval(3600))
                 && s.showsSyncPauseCard(now: now.addingTimeInterval(25 * 3600)),
                 "«Ahora no» la oculta 24 horas")

        // Tras actualizar (la cuenta ya es de un formato que se entiende), se reanuda sola.
        fake.setRemote(future, stamp: "s10")
        await s.syncNow()
        r.expect(s.syncState.paused == nil && s.syncEnvironment?.ledger.pause == nil,
                 "Cuando la cuenta vuelve a ser legible la pausa se quita sola")
        r.equal(s.toast?.message, DataTexts.syncResumed, "Al reanudarse se avisa «Sincronización reanudada»")

        // «Descargar desde tu cuenta» tampoco baja datos más nuevos.
        let recFake = FakeSyncTransport()
        let rec = syncedStore(recFake, name: "Local")
        rec.dataProblem = .locked
        recFake.remote = SyncService.Remote(payload: newer, stamp: "s9", updatedAt: Date())
        let message = await rec.resolveDataProblemFromAccount()
        r.expect(message != nil && rec.data.userName == "Local" && rec.dataProblem != nil,
                 "«Descargar desde tu cuenta» no baja datos de una versión más nueva")

        // Datos de tu cuenta con un elemento que aquí no se entiende: ni se bajan ni se pisan.
        let oddFake = FakeSyncTransport()
        let odd = syncedStore(oddFake, name: "Local")
        var withReminders = AppData()
        withReminders.reminders = [ReminderItem(title: "Uno"), ReminderItem(title: "Raro")]
        oddFake.remote = SyncService.Remote(payload: jsonBreaking(withReminders, field: "reminders", index: 1,
                                                                  set: "bucket", to: "algoNuevo"),
                                            stamp: "s5", updatedAt: Date())
        odd.data.userName = "Cambio"
        await odd.syncNow()
        r.expect(oddFake.uploads.isEmpty && odd.data.userName == "Cambio" && odd.syncState.error == DataTexts.syncAccountItemsUnreadable,
                 "Si algo de tu cuenta no se entiende aquí, no se baja ni se pisa")
    }

    /// A4 · Con un problema al abrir no se sube nada hasta que eliges.
    private static func recoveryChecks(_ r: DiagnosticRecorder) async {
        let aside = FileManager.default.temporaryDirectory.appendingPathComponent("LifeOS-no-se-pudo-abrir-prueba.json")
        let fake = FakeSyncTransport()
        let s = syncedStore(fake, name: "En tu cuenta")
        s.dataProblem = .unreadable(setAside: aside)
        s.data = AppData()
        s.data.userName = "Editado sin decidir"
        await s.syncNow()
        r.expect(fake.fetches == 0 && fake.uploads.isEmpty && !s.canSync,
                 "Con el archivo dañado sin resolver no se sincroniza nada")
        r.expect(!s.backUpNow(), "Ni se escriben copias de seguridad")

        s.dataIncident = DataIncident(date: Date(), setAsideName: "x.json", resolution: nil)
        let fromAccount = await s.resolveDataProblemFromAccount()
        r.expect(fromAccount == nil && s.dataProblem == nil && s.data.userName == "En tu cuenta" && fake.uploads.isEmpty,
                 "«Descargar desde tu cuenta» trae tus datos sin subir nada", fromAccount ?? s.data.userName)
        r.expect(s.dataIncident?.resolution == .downloaded && s.toast?.message == DataTexts.recoveryDownloaded,
                 "Se avisa «Datos descargados de tu cuenta» y Diagnóstico lo recuerda")

        let freshFake = FakeSyncTransport()
        let f = syncedStore(freshFake)
        f.dataProblem = .unreadable(setAside: aside)
        f.dataIncident = DataIncident(date: Date(), setAsideName: "x.json", resolution: nil)
        f.resolveDataProblemStartingFresh()
        await f.syncNow()
        r.expect(f.dataProblem == nil && f.data.habits.isEmpty && f.syncEnvironment?.ledger.enabled == false && freshFake.uploads.isEmpty,
                 "«Empezar de cero» con cuenta desactiva la sincronización y no vacía tu cuenta")
        r.equal(f.dataIncident?.resolution, .startedFresh, "Diagnóstico recuerda que se empezó de cero")

        let restoreFake = FakeSyncTransport()
        let b = syncedStore(restoreFake)
        b.dataProblem = .unreadable(setAside: aside)
        var backup = AppData()
        backup.userName = "Copia"
        backup.habits = [Habit(name: "De la copia")]
        let copyDate = Calendar.app.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 21, minute: 14))!
        b.dataIncident = DataIncident(date: Date(), setAsideName: "x.json", resolution: nil)
        b.resolveDataProblem(restoring: backup, backupDate: copyDate)
        r.expect(b.dataProblem == nil && b.data.userName == "Copia" && b.canSync,
                 "Restaurar una copia resuelve el problema y vuelve a permitir sincronizar")
        r.equal(b.toast?.message, "Copia del 20 dic restaurada", "Al restaurar se avisa de qué copia se usó")
        r.equal(b.dataIncident?.resolution, .restored(backupDate: copyDate), "Diagnóstico recuerda que se restauró una copia")

        // Sin conexión: se dice así y el problema sigue sin resolver.
        let off = syncStore(OfflineTransport())
        off.dataProblem = .unreadable(setAside: aside)
        let offMessage = await off.resolveDataProblemFromAccount()
        r.expect(offMessage == DataTexts.recoveryOffline && off.dataProblem != nil,
                 "Sin conexión, «Descargar desde tu cuenta» lo dice y no resuelve nada", offMessage ?? "nada")
    }

    /// Almacén ya sincronizado con `fake` (versión «s0» con `name` en ambos lados).
    static func syncedStore(_ fake: FakeSyncTransport, name: String = "Base", directory: URL? = nil) -> AppStore {
        let s = syncStore(fake, directory: directory)
        var base = AppData()
        base.userName = name
        base.habits = [Habit(name: "Leer")]
        s.data = base
        fake.setRemote(base, stamp: "s0")
        let ledger = s.syncEnvironment!.ledger
        ledger.user = syncUser
        ledger.stamp = "s0"
        ledger.digest = SyncService.payload(s.data).map(SyncService.digest)
        ledger.dirty = false
        return s
    }

    /// A3 · No perder cambios durante una sincronización.
    private static func concurrentEditChecks(_ r: DiagnosticRecorder) async {
        func name(_ payload: Data?) -> String? {
            payload.flatMap { SyncService.merged(remote: $0, keepingDeviceFieldsOf: AppData()) }?.userName
        }

        // Editar durante la subida.
        let up = FakeSyncTransport()
        let s1 = syncedStore(up)
        s1.data.userName = "Editado antes"
        up.duringUpload = { s1.data.userName = "Editado durante la subida" }
        await s1.syncNow()
        r.equal(up.uploads.count, 2, "Si editas durante la subida se vuelve a subir")
        r.equal(name(up.uploads.last), "Editado durante la subida", "Lo editado durante la subida llega a tu cuenta")
        r.expect(s1.syncEnvironment?.ledger.dirty == false
                 && s1.syncEnvironment?.ledger.digest == SyncService.payload(s1.data).map(SyncService.digest),
                 "Solo se marca como subido cuando lo subido coincide con lo que hay")
        r.equal(s1.data.userName, "Editado durante la subida", "La edición no se pierde en el iPhone")

        // Una petición de sincronizar mientras ya hay una en marcha no se pierde.
        let retry = FakeSyncTransport()
        let s2 = syncedStore(retry)
        retry.duringFetch = { await s2.syncNow() }
        await s2.syncNow()
        r.equal(retry.fetches, 2, "El reintento pedido durante una sincronización se hace al terminar")

        // Bajada con cambios locales pendientes: tu cuenta cambió en otro dispositivo
        // y aquí hay cambios sin subir.
        let conflict = FakeSyncTransport()
        let s3 = syncedStore(conflict)
        s3.data.userName = "Cambio sin subir"
        var other = AppData()
        other.userName = "Otro dispositivo"
        conflict.setRemote(other, stamp: "s1")
        await s3.syncNow()
        r.equal(s3.data.userName, "Cambio sin subir", "No se baja nada encima de cambios sin subir")
        r.expect(conflict.uploads.isEmpty && s3.syncState.conflict != nil,
                 "Ni se suben encima de tu cuenta: se pregunta qué versión conservar", "subidas \(conflict.uploads.count)")

        // Editar mientras se lee tu cuenta, cuando tocaba bajar: no se pisa la edición.
        let during = FakeSyncTransport()
        let s4 = syncedStore(during)
        during.setRemote(other, stamp: "s1")
        during.duringFetch = { s4.data.userName = "Editado al leer" }
        await s4.syncNow()
        r.equal(s4.data.userName, "Editado al leer", "Una bajada no pisa lo editado mientras se leía la cuenta")
        r.expect(during.uploads.isEmpty && s4.syncState.conflict != nil && s4.syncEnvironment?.ledger.dirty == true,
                 "Y como tu cuenta también cambió, esa edición queda pendiente y se pregunta qué versión conservar")

        // B2 · Tras actualizar desde la versión anterior, un cambio solo de Salud no cuenta
        // como cambio tuyo: los cambios de otro iPhone se bajan en vez de pisarse.
        let upgraded = FakeSyncTransport()
        let s6 = syncedStore(upgraded)
        s6.syncEnvironment?.ledger.digest = mainStyleDigest(s6.data)
        s6.data.health = HealthSnapshot(days: [HealthDay(date: today, sleepMinutes: 420)])
        upgraded.setRemote(other, stamp: "s1")
        await s6.syncNow()
        r.expect(upgraded.uploads.isEmpty && s6.data.userName == "Otro dispositivo",
                 "Tras actualizar la app, un cambio de Salud no pisa los cambios de otro iPhone", s6.data.userName)

        // Sin cambios en ningún lado y la cuenta cambió: la bajada sí se aplica.
        let down = FakeSyncTransport()
        let s5 = syncedStore(down)
        down.setRemote(other, stamp: "s1")
        await s5.syncNow()
        r.expect(s5.data.userName == "Otro dispositivo" && down.uploads.isEmpty,
                 "Sin cambios aquí, los de otro dispositivo se bajan", s5.data.userName)
    }

    /// Espera (como mucho `timeout` segundos) a que se cumpla `condition`.
    static func waitUntil(timeout: TimeInterval = 2, _ condition: () -> Bool) async {
        let end = Date().addingTimeInterval(timeout)
        while !condition() && Date() < end {
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
    }

    /// I1 y reintentos · La sincronización automática de verdad (con esperas cortas).
    private static func autoSyncChecks(_ r: DiagnosticRecorder) async {
        func name(_ payload: Data?) -> String? {
            payload.flatMap { SyncService.merged(remote: $0, keepingDeviceFieldsOf: AppData()) }?.userName
        }
        func auto(_ s: AppStore) {
            s.syncEnvironment?.autoSync = true
            s.syncEnvironment?.autoSyncDelay = 0.01
            s.syncEnvironment?.retryBase = 0.02
        }

        // Editar durante la subida no cancela la sincronización en marcha.
        let fake = FakeSyncTransport()
        fake.respectsCancellation = true
        let s = syncedStore(fake)
        auto(s)
        fake.duringUpload = { s.data.userName = "Editado durante la subida" }
        s.data.userName = "Primer cambio"
        await waitUntil { fake.uploads.count >= 2 && !s.syncState.running }
        r.expect(fake.cancelledUploads == 0 && s.syncState.error == nil && name(fake.uploads.last) == "Editado durante la subida",
                 "Con la subida automática, editar durante la subida no la cancela ni da «Sin conexión»",
                 "canceladas \(fake.cancelledUploads), subidas \(fake.uploads.count)")
        s.syncEnvironment?.autoSync = false

        // Tras un error de red se reintenta solo.
        let flaky = FakeSyncTransport()
        let f = syncedStore(flaky)
        auto(f)
        flaky.failures = 2
        f.data.userName = "Sin conexión al principio"
        await waitUntil { flaky.uploads.count == 1 && !f.syncState.running }
        r.expect(flaky.fetches == 3 && f.syncState.error == nil && name(flaky.uploads.last) == "Sin conexión al principio",
                 "Tras un error de red se reintenta solo, con espera creciente", "lecturas \(flaky.fetches)")
        r.expect(AppStore.retryDelay(attempt: 1, base: 30) == 30 && AppStore.retryDelay(attempt: 3, base: 30) == 120
                 && AppStore.retryDelay(attempt: 20, base: 30) == 900,
                 "Los reintentos esperan 30 s, 1 min, 2 min… hasta 15 min")
        f.syncEnvironment?.autoSync = false

        // Lo pedido durante la última pasada permitida queda pendiente y se programa.
        let busy = FakeSyncTransport()
        let b = syncedStore(busy)
        var edits = 0
        busy.everyUpload = {
            guard edits < AppStore.maxSyncPasses else { return }
            edits += 1
            b.data.userName = "Edición \(edits)"
        }
        auto(b)
        b.data.userName = "Edición 0"
        await waitUntil { busy.uploads.count > AppStore.maxSyncPasses && !b.syncState.running
                          && b.syncEnvironment?.ledger.dirty == false }
        r.expect(name(busy.uploads.last) == "Edición \(AppStore.maxSyncPasses)" && b.syncEnvironment?.ledger.dirty == false,
                 "Un cambio hecho durante la última pasada no se pierde: queda pendiente y se sube después",
                 "subidas \(busy.uploads.count)")
        b.syncEnvironment?.autoSync = false
    }

    /// B3, I3 · Las copias que se guardan al sincronizar no se pisan y se conservan.
    private static func snapshotChecks(_ r: DiagnosticRecorder) async {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("lifeos-sync-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: dir) }
        func copies(_ prefix: String, _ base: URL) -> [URL] { Backup.snapshots(prefix: prefix, in: base.appendingPathComponent("Copias")) }

        // Conflicto en el que eliges «Este iPhone»: la versión de tu cuenta se guarda en Copias.
        let conflictDir = dir.appendingPathComponent("conflicto")
        let fake = FakeSyncTransport()
        let s = syncedStore(fake, directory: conflictDir)
        s.data.userName = "Cambio sin subir"
        var other = AppData()
        other.userName = "Otro dispositivo"
        fake.setRemote(other, stamp: "s1")
        let replaced = fake.remote?.payload
        await s.syncNow()
        _ = await s.resolveSyncConflict(keeping: .thisDevice)
        let saved = copies(Backup.discardedAccountPrefix, conflictDir)
        r.expect(saved.count == 1 && saved.first.flatMap { try? Data(contentsOf: $0) } == replaced,
                 "Si se sustituye la versión de tu cuenta, antes se guarda en Copias", "\(saved.map(\.lastPathComponent))")
        // Otro conflicto: la primera copia no se pisa.
        s.data.userName = "Otro cambio"
        other.userName = "Otro más"
        fake.setRemote(other, stamp: "s2")
        await s.syncNow()
        _ = await s.resolveSyncConflict(keeping: .thisDevice)
        r.equal(copies(Backup.discardedAccountPrefix, conflictDir).count, 2, "Cada copia de tu cuenta sustituida tiene nombre propio y no pisa la anterior")

        // Al bajar, lo de aquí se guarda antes, también con nombre propio.
        let downDir = dir.appendingPathComponent("bajada")
        let down = FakeSyncTransport()
        let d = syncedStore(down, directory: downDir)
        for (i, stamp) in ["s1", "s2"].enumerated() {
            var remote = AppData()
            remote.userName = "Remoto \(i)"
            down.setRemote(remote, stamp: stamp)
            await d.syncNow()
        }
        r.equal(copies(Backup.beforeSyncPrefix, downDir).count, 2, "Cada bajada guarda antes lo de aquí sin pisar la copia anterior")

        // I2 · La subida llegó al servidor pero se perdió la respuesta: no es un conflicto.
        let lostDir = dir.appendingPathComponent("respuesta-perdida")
        let lost = FakeSyncTransport()
        let l = syncedStore(lost, directory: lostDir)
        l.data.userName = "Subido sin respuesta"
        lost.loseNextResponse = true
        await l.syncNow()
        let failedFirst = l.syncState.error != nil
        await l.syncNow()
        r.expect(failedFirst && lost.uploads.count == 1 && l.syncState.error == nil
                 && copies(Backup.replacedAccountPrefix, lostDir).isEmpty && l.syncEnvironment?.ledger.dirty == false
                 && l.syncState.conflict == nil,
                 "Si se pierde la respuesta de una subida, después se reconoce y no se vuelve a subir ni se pregunta nada",
                 "subidas \(lost.uploads.count), copias \(copies(Backup.replacedAccountPrefix, lostDir).count)")
        l.data.userName = "Y luego otro cambio"
        lost.loseNextResponse = true
        await l.syncNow()
        l.data.userName = "Cambio tras la respuesta perdida"
        await l.syncNow()
        r.expect(lost.uploads.count == 3 && copies(Backup.replacedAccountPrefix, lostDir).isEmpty
                 && l.syncEnvironment?.ledger.dirty == false && l.syncState.conflict == nil,
                 "Con cambios después de una respuesta perdida se suben sin preguntar (no es un conflicto)",
                 "subidas \(lost.uploads.count), copias \(copies(Backup.replacedAccountPrefix, lostDir).count)")

        // I3 · Restaurar una copia en la hoja de recuperación: antes de subirla se guarda tu cuenta.
        let restoreDir = dir.appendingPathComponent("restaurar")
        let rf = FakeSyncTransport()
        let rs = syncedStore(rf, name: "En tu cuenta", directory: restoreDir)
        let accountBefore = rf.remote?.payload
        rs.dataProblem = .unreadable(setAside: restoreDir)
        var backup = AppData()
        backup.userName = "Copia de ayer"
        rs.resolveDataProblem(restoring: backup, backupDate: Date())
        await rs.syncNow()
        let kept = copies(Backup.replacedAccountPrefix, restoreDir)
        r.expect(rf.uploads.count == 1 && kept.count == 1 && kept.first.flatMap { try? Data(contentsOf: $0) } == accountBefore,
                 "Al restaurar una copia, la versión de tu cuenta se guarda en Copias antes de subirla",
                 "subidas \(rf.uploads.count), copias \(kept.count)")

        // Se conservan las 10 más recientes de cada tipo y la rotación diaria no las borra.
        let many = dir.appendingPathComponent("muchas")
        for i in 0..<12 {
            try? Backup.writeSnapshot(Data("{\"n\":\(i)}".utf8), prefix: Backup.replacedAccountPrefix, in: many,
                                      now: today.addingTimeInterval(Double(i)))
        }
        for back in 0..<3 {
            try? Backup.write(Data("{}".utf8), to: many, keep: 1, includeLatest: false, now: today.adding(days: -back))
        }
        let left = Backup.snapshots(prefix: Backup.replacedAccountPrefix, in: many)
        r.expect(left.count == Backup.keepSnapshots && left.first.flatMap { try? Data(contentsOf: $0) } == Data("{\"n\":11}".utf8),
                 "Se conservan las 10 copias más recientes de cada tipo, también tras la rotación diaria", "\(left.count)")
    }

    /// A2 · Las lecturas piden solo tu fila y rechazan cualquier fila de otro usuario.
    private static func ownRowChecks(_ r: DiagnosticRecorder) async {
        let path = SyncService.readPath(select: "user_id,data,updated_at", userID: syncUser)
        r.expect(path.contains("user_id=eq.\(syncUser)"), "Las lecturas piden solo la fila del usuario con sesión", path)
        let own: [[String: Any]] = [["user_id": syncUser, "updated_at": "a"]]
        r.expect((try? SyncService.ownRow(in: own, userID: syncUser))?["updated_at"] as? String == "a",
                 "La fila propia se acepta")
        var rejected = false
        do { _ = try SyncService.ownRow(in: own + [["user_id": otherUser]], userID: syncUser) } catch { rejected = true }
        r.expect(rejected, "Si llega una fila de otro usuario se rechaza la respuesta entera")

        // Red simulada: el servidor ignora el filtro y devuelve la fila de otro usuario.
        var foreign = AppData()
        foreign.userName = "Otra persona"
        foreign.habits = [Habit(name: "Ajeno")]
        let net = DiagnosticNetwork { req in
            if req.httpMethod == "POST" { return (500, Data()) }
            return (200, (try? JSONSerialization.data(withJSONObject: [row(user: otherUser, foreign, stamp: "2026-12-21T10:00:00+00:00")])) ?? Data())
        }
        let s = syncStore(SupabaseSyncTransport(session: net.session))
        s.data.userName = "Yo"
        s.data.habits = [Habit(name: "Mío")]
        await s.syncNow()
        let get = net.requests.first { $0.httpMethod != "POST" }
        r.expect(get?.url?.absoluteString.contains("user_id=eq.\(syncUser)") == true,
                 "La petición a la red lleva el filtro por usuario", get?.url?.absoluteString ?? "sin petición")
        r.expect(s.data.userName == "Yo" && s.data.habits.map(\.name) == ["Mío"],
                 "Una fila de otro usuario no toca los datos locales", s.data.userName)
        r.equal(net.requests.filter { $0.httpMethod == "POST" }.count, 0, "Con una fila ajena no se sube nada")
        r.equal(s.syncState.error, DataTexts.syncForeignRow, "Se avisa de que la respuesta no era tuya")
        r.expect(s.syncEnvironment?.ledger.stamp == nil, "La marca de otro usuario no se guarda")

        // Control: con la fila propia, la misma red sí trae los datos.
        var mine = AppData()
        mine.userName = "Desde tu cuenta"
        mine.habits = [Habit(name: "Leer")]
        let okNet = DiagnosticNetwork { _ in
            (200, (try? JSONSerialization.data(withJSONObject: [row(user: syncUser, mine, stamp: "2026-12-21T11:00:00+00:00")])) ?? Data())
        }
        let ok = syncStore(SupabaseSyncTransport(session: okNet.session))
        await ok.syncNow()
        r.equal(ok.data.userName, "Desde tu cuenta", "Con la fila propia los datos de tu cuenta sí llegan")

        // I6 · La respuesta de la subida también se comprueba: si dice que la fila es de otro, no se da por subido.
        let upNet = DiagnosticNetwork { req in
            if req.httpMethod == "POST" {
                return (201, (try? JSONSerialization.data(withJSONObject: [["user_id": otherUser, "updated_at": "z"]])) ?? Data())
            }
            return (200, Data("[]".utf8))
        }
        let up = syncStore(SupabaseSyncTransport(session: upNet.session))
        up.data.userName = "Para subir"
        await up.syncNow()
        r.expect(upNet.requests.contains { $0.httpMethod == "POST" } && up.syncEnvironment?.ledger.stamp == nil
                 && up.syncEnvironment?.ledger.dirty == true && up.syncState.error == DataTexts.syncForeignRow,
                 "Si la respuesta de la subida es de otro usuario, no se da por subido",
                 up.syncState.error ?? "sin error")

        // La consulta barata de la marca también filtra y rechaza filas ajenas.
        let stampNet = DiagnosticNetwork { _ in
            (200, (try? JSONSerialization.data(withJSONObject: [["user_id": otherUser, "updated_at": "x"]])) ?? Data())
        }
        var stampRejected = false
        do { _ = try await SyncService.fetchStamp(userID: syncUser, token: "t", session: stampNet.session) } catch { stampRejected = true }
        r.expect(stampRejected && stampNet.requests.first?.url?.absoluteString.contains("user_id=eq.\(syncUser)") == true,
                 "La consulta de la marca también filtra y rechaza filas ajenas")
    }
}

// MARK: - Red simulada

/// Responde a las peticiones de un URLSession sin salir a internet y apunta las
/// que recibe. Todas usan la misma sesión (crear una por prueba es lento en un
/// simulador recién arrancado); responde la última red creada, porque las pruebas
/// se ejecutan una detrás de otra.
final class DiagnosticNetwork: @unchecked Sendable {
    typealias Handler = (URLRequest) -> (Int, Data)

    static let sharedSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [DiagnosticURLProtocol.self]
        return URLSession(configuration: config)
    }()

    private let lock = NSLock()
    private var recorded: [URLRequest] = []
    private let handler: Handler
    var session: URLSession { Self.sharedSession }

    init(_ handler: @escaping Handler) {
        self.handler = handler
        DiagnosticURLProtocol.current = self
    }

    var requests: [URLRequest] { lock.lock(); defer { lock.unlock() }; return recorded }

    fileprivate func respond(_ request: URLRequest) -> (Int, Data) {
        lock.lock(); recorded.append(request); lock.unlock()
        return handler(request)
    }
}

final class DiagnosticURLProtocol: URLProtocol {
    private static let lock = NSLock()
    private static weak var _current: DiagnosticNetwork?
    static var current: DiagnosticNetwork? {
        get { lock.lock(); defer { lock.unlock() }; return _current }
        set { lock.lock(); _current = newValue; lock.unlock() }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let (status, body) = Self.current?.respond(request) ?? (599, Data())
        let response = HTTPURLResponse(url: request.url ?? URL(string: "about:blank")!, statusCode: status,
                                       httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

/// Cuenta simulada en memoria para probar `syncNow` paso a paso. Los ganchos
/// `duringFetch` y `duringUpload` se ejecutan una vez, mientras «la red» responde.
@MainActor
final class FakeSyncTransport: SyncTransport {
    var remote: SyncService.Remote?
    private(set) var uploads: [Data] = []
    private(set) var fetches = 0
    var duringFetch: (() async -> Void)?
    var duringUpload: (() async -> Void)?
    /// Se ejecuta en cada subida (no solo en la primera).
    var everyUpload: (() async -> Void)?
    /// Como URLSession: si la tarea se cancela durante la subida, falla.
    var respectsCancellation = false
    /// Subidas que se cancelaron a medias.
    private(set) var cancelledUploads = 0
    /// Las primeras `failures` lecturas fallan como sin conexión.
    var failures = 0
    /// La subida llega al servidor pero la respuesta se pierde (una vez).
    var loseNextResponse = false
    /// Las siguientes `uploadFailures` subidas no llegan al servidor (sin conexión).
    var uploadFailures = 0
    private var counter = 0

    func setRemote(_ data: AppData, stamp: String, device: String? = nil) {
        remote = SyncService.payload(data).map { SyncService.Remote(payload: $0, stamp: stamp, updatedAt: Date(), device: device) }
    }

    func fetch(userID: String, token: String) async throws -> SyncService.Remote? {
        fetches += 1
        if failures > 0 {
            failures -= 1
            throw URLError(.notConnectedToInternet)
        }
        let answer = remote
        if let hook = duringFetch { duringFetch = nil; await hook() }
        return answer
    }

    func upload(_ payload: Data, userID: String, device: String, token: String) async throws -> String {
        if uploadFailures > 0 {
            uploadFailures -= 1
            throw URLError(.notConnectedToInternet)
        }
        uploads.append(payload)
        if let hook = duringUpload { duringUpload = nil; await hook() }
        if let hook = everyUpload { await hook() }
        if respectsCancellation {
            await Task.yield()
            if Task.isCancelled {
                cancelledUploads += 1
                throw CancellationError()
            }
        }
        counter += 1
        let stamp = "subida-\(counter)"
        remote = SyncService.Remote(payload: payload, stamp: stamp, updatedAt: Date(), device: device)
        if loseNextResponse {
            loseNextResponse = false
            throw URLError(.networkConnectionLost)
        }
        return stamp
    }
}

/// Simula no tener conexión: la red falla con «sin internet».
@MainActor
final class OfflineTransport: SyncTransport {
    func fetch(userID: String, token: String) async throws -> SyncService.Remote? { throw URLError(.notConnectedToInternet) }
    func upload(_ payload: Data, userID: String, device: String, token: String) async throws -> String {
        throw URLError(.notConnectedToInternet)
    }
}
