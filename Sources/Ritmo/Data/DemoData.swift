import Foundation

/// Datos de ejemplo para probar la app (argumento de arranque `-demo YES`)
/// y para las capturas automáticas.
extension AppStore {
    func loadDemo() {
        var d = AppData()
        d.seeded = true
        d.onboarded = true
        d.userName = "Iker"
        let cal = Calendar.app
        let today = Date().startOfDay
        func at(_ h: Int, _ m: Int = 0, _ day: Date = today) -> Date {
            cal.date(bySettingHour: h, minute: m, second: 0, of: day)!
        }
        let now = Date()
        d.events = [
            CalendarEvent(title: "Reunión de equipo", start: now.addingTimeInterval(-3 * 3600), end: now.addingTimeInterval(-2 * 3600), colorIndex: 0),
            CalendarEvent(title: "Comida con Mia", start: now.addingTimeInterval(45 * 60), end: now.addingTimeInterval(105 * 60), colorIndex: 2),
            CalendarEvent(title: "Clase de yoga", start: now.addingTimeInterval(4 * 3600), end: now.addingTimeInterval(5 * 3600), colorIndex: 3),
            CalendarEvent(title: "Dentista", start: at(17, 30, today.adding(days: 1)), end: at(18, 30, today.adding(days: 1)), colorIndex: 4),
            CalendarEvent(title: "Cumpleaños de Sara", start: today.adding(days: 4), end: today.adding(days: 5), allDay: true, colorIndex: 1),
        ]
        d.reminders = [
            ReminderItem(title: "Regalo para Sara"),
            ReminderItem(title: "Probar la receta de pasta"),
            ReminderItem(title: "Llamar a mamá", bucket: .today, priority: true),
            ReminderItem(title: "Renovar el DNI", bucket: .scheduled, dueDate: at(10, 0, today.adding(days: 3)), hasAlarm: true),
            ReminderItem(title: "Comprar zapatillas", bucket: .tomorrow, dueDate: today.adding(days: 1)),
            ReminderItem(title: "Enviar factura", bucket: .today, isDone: true, completedAt: now),
        ]
        var water = Habit(name: "Beber agua", icon: "drop.fill", colorIndex: 0, kind: .count, target: 8)
        var read = Habit(name: "Leer 20 páginas", icon: "book.fill", colorIndex: 3)
        var med = Habit(name: "Meditar", icon: "leaf.fill", colorIndex: 1, kind: .minutes, target: 10)
        let walk = Habit(name: "Caminar", icon: "figure.walk", colorIndex: 5)
        for i in 1...40 where i % 5 != 0 {
            read.log[DayKey.of(today.adding(days: -i))] = 1
            water.log[DayKey.of(today.adding(days: -i))] = i % 3 == 0 ? 5 : 8
            if i % 2 == 0 { med.log[DayKey.of(today.adding(days: -i))] = 10 }
        }
        read.log[DayKey.of(today)] = 1
        water.log[DayKey.of(today)] = 5
        d.habits = [water, read, med, walk]
        d.days[DayKey.of(today)] = DayNote(intention: "Hacer menos, pero mejor.", water: 5, focusMinutes: 50)
        d.routines = [DailyRoutine(name: "Rutina de mañana", icon: "sunrise.fill", colorIndex: 2, time: at(7), steps: [
            RoutineStep(title: "Vaso de agua", minutes: 1), RoutineStep(title: "Estiramientos", minutes: 10),
            RoutineStep(title: "Planificar el día", minutes: 5)])]
        d.routines[0].log[DayKey.of(today)] = [d.routines[0].steps[0].id]
        d.challenges = [Challenge(length: .d21, title: "21 días sin azúcar", rules: ["Sin azúcar añadido"],
                                  startDate: today.adding(days: -8),
                                  completedDays: Set((0...8).map { DayKey.of(today.adding(days: -$0)) }))]
        self.data = d
        self.install(StarterPlans.all[1])
        // Historial de entrenos
        for w in 0..<8 {
            for (k, t) in self.data.templates.enumerated() where (w + k) % 2 == 0 || w < 2 {
                let start = today.adding(days: -7 * w - k * 2).addingTimeInterval(18 * 3600)
                let logs = t.exercises.map { p in
                    ExerciseLog(exerciseID: p.exerciseID, sets: (0..<p.sets).map { _ in
                        SetLog(reps: p.reps, weight: 40 + Double(8 - w) * 2.5, done: true) })
                }
                self.data.sessions.append(WorkoutSession(templateID: t.id, name: t.name, start: start,
                                                          end: start.addingTimeInterval(3300), exercises: logs))
            }
        }
        for i in 0..<30 { self.addWeight(78.4 - Double(i) * 0.06 + (i % 3 == 0 ? 0.3 : 0), date: today.adding(days: -29 + i)) }
    }

    /// Arranque con `-demo YES`: carga los datos de ejemplo una sola vez.
    func applyLaunchArguments() {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "demo") && !defaults.bool(forKey: "demoLoaded") {
            loadDemo()
            defaults.set(true, forKey: "demoLoaded")
        }
    }
}
