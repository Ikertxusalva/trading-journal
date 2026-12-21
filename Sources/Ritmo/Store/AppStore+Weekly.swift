import Foundation

// MARK: - Revisión semanal
//
// Junta en un sitio lo que está repartido en cinco pestañas: hábitos, entrenos,
// sueño, uso del móvil y foco, comparado con la semana anterior. El fin de semana
// (y el lunes, para la semana que acaba de terminar) Inicio invita a revisarla y a
// escribir la intención de la semana siguiente.

/// Cómo fue un hábito durante la semana.
struct HabitWeek: Identifiable, Hashable {
    var id: UUID { habit.id }
    var habit: Habit
    var done: Int
    var due: Int
    var rate: Double { due == 0 ? 0 : Double(done) / Double(due) }
}

struct WeeklyReview {
    var weekStart: Date
    /// Días de la semana ya vividos (hasta hoy incluido).
    var daysElapsed: Int
    /// Proporción media de hábitos cumplidos (nil si no tocaba ninguno).
    var habitRate: Double?
    var habitRateDelta: Double?
    var habits: [HabitWeek]
    var workouts: Int
    var workoutGoal: Int
    var workoutsDelta: Int
    var avgSleep: Int?
    var sleepDelta: Int?
    /// Puntuación media de sueño (0–100) y diferencia con la semana anterior.
    var avgSleepScore: Int? = nil
    var sleepScoreDelta: Int? = nil
    /// Noches acostándote a menos de 45 min de tu hora habitual (mediana), de las registradas.
    var regularNights: Int = 0
    var trackedNights: Int = 0
    /// Pulso en reposo medio y diferencia con la semana anterior (lpm).
    var avgRestingHR: Int? = nil
    var restingHRDelta: Int? = nil
    /// Uso medio del móvil al día, en segundos (nil sin datos).
    var avgPhone: Int?
    var phoneDelta: Int?
    var focusMinutes: Int
    var remindersDone: Int

    var weekEnd: Date { weekStart.adding(days: 6) }
    var best: HabitWeek? { habits.filter { $0.due > 0 }.max { $0.rate < $1.rate } }
    var weakest: HabitWeek? {
        let w = habits.filter { $0.due > 0 }.min { $0.rate < $1.rate }
        return w.flatMap { $0.rate < 1 && $0.id != best?.id ? $0 : nil }
    }
    var rangeText: String { "\(weekStart.formatted("d")) – \(weekEnd.formatted("dMMM"))" }
}

extension AppStore {
    static func weekKey(_ date: Date) -> String { DayKey.of(date.startOfWeek) }

    func weekNote(_ date: Date) -> WeekNote { data.weeks[Self.weekKey(date)] ?? WeekNote() }

    func updateWeek(_ date: Date, _ change: (inout WeekNote) -> Void) {
        var note = weekNote(date)
        change(&note)
        data.weeks[Self.weekKey(date)] = note
    }

    /// Semana que toca revisar hoy: la actual el sábado y el domingo, la anterior el lunes.
    /// nil entre semana o si ya está revisada.
    func weekToReview(now: Date = Date()) -> Date? {
        let start: Date
        switch now.weekday {
        case 7, 1: start = now.startOfWeek         // sábado, domingo
        case 2: start = now.startOfWeek.adding(days: -7) // lunes
        default: return nil
        }
        return weekNote(start).reviewedAt == nil ? start : nil
    }

    func weeklyReview(for date: Date, now: Date = Date()) -> WeeklyReview {
        let start = date.startOfWeek
        let prevStart = start.adding(days: -7)
        let today = now.startOfDay
        func days(from s: Date) -> [Date] { (0..<7).map { s.adding(days: $0) }.filter { $0 <= today } }
        let current = days(from: start), previous = days(from: prevStart)

        func habitRate(_ ds: [Date]) -> Double? {
            let rates = ds.compactMap(habitCompletion(on:))
            return rates.isEmpty ? nil : rates.reduce(0, +) / Double(rates.count)
        }
        let rate = habitRate(current), prevRate = habitRate(previous)

        let habits = data.habits.map { h -> HabitWeek in
            let due = current.filter { isHabitDue(h, on: $0) && habitStart(h) <= $0 }
            return HabitWeek(habit: h, done: due.filter { habitValue(h, on: $0) >= h.target }.count, due: due.count)
        }

        func sessions(_ s: Date) -> Int {
            data.sessions.filter { $0.start >= s && $0.start < s.adding(days: 7) }.count
        }

        func sleep(_ ds: [Date]) -> Int? {
            let xs = ds.compactMap { d in data.health?.days.first { $0.date.isSameDay(d) }?.sleepMinutes }.filter { $0 > 0 }
            return xs.isEmpty ? nil : xs.reduce(0, +) / xs.count
        }
        func phone(_ ds: [Date]) -> Int? {
            let xs = ds.map(detoxSummary(on:)).filter(\.hasData).map(\.total)
            return xs.isEmpty ? nil : xs.reduce(0, +) / xs.count
        }
        func avgInt(_ xs: [Double]) -> Int? { xs.isEmpty ? nil : Int((xs.reduce(0, +) / Double(xs.count)).rounded()) }
        func sleepScore(_ ds: [Date]) -> Int? {
            guard let h = data.health else { return nil }
            return avgInt(ds.compactMap { h.sleepScore(on: $0) }.map(Double.init))
        }
        func restingHR(_ ds: [Date]) -> Int? {
            avgInt(ds.compactMap { d in data.health?.days.first { $0.date.isSameDay(d) }?.restingHR })
        }
        let beds = current.compactMap { d in data.health?.days.first { $0.date.isSameDay(d) }?.bedtime }
            .map(HealthSnapshot.minutesAfterNoon)
        // Mediana: una noche muy tarde no cambia tu hora habitual.
        let bedMid = beds.isEmpty ? 0 : beds.sorted()[beds.count / 2]
        let regular = beds.filter { abs($0 - bedMid) <= 45 }.count
        let sc = sleepScore(current), scPrev = sleepScore(previous)
        let hr = restingHR(current), hrPrev = restingHR(previous)
        let sl = sleep(current), slPrev = sleep(previous)
        let ph = phone(current), phPrev = phone(previous)

        let end = start.adding(days: 7)
        return WeeklyReview(
            weekStart: start,
            daysElapsed: current.count,
            habitRate: rate,
            habitRateDelta: rate.flatMap { r in prevRate.map { r - $0 } },
            habits: habits,
            workouts: sessions(start),
            workoutGoal: data.weeklyWorkoutGoal,
            workoutsDelta: sessions(start) - sessions(prevStart),
            avgSleep: sl, sleepDelta: sl.flatMap { s in slPrev.map { s - $0 } },
            avgSleepScore: sc, sleepScoreDelta: sc.flatMap { s in scPrev.map { s - $0 } },
            regularNights: regular, trackedNights: beds.count,
            avgRestingHR: hr, restingHRDelta: hr.flatMap { h in hrPrev.map { h - $0 } },
            avgPhone: ph, phoneDelta: ph.flatMap { p in phPrev.map { p - $0 } },
            focusMinutes: current.reduce(0) { $0 + day($1).focusMinutes },
            remindersDone: data.reminders.filter { r in r.completedAt.map { $0 >= start && $0 < end } ?? false }.count)
    }

    /// Resumen en dos o tres frases, con reglas sencillas (sin IA ni conexión).
    func weeklyInsight(_ r: WeeklyReview) -> String {
        var parts: [String] = []
        if let rate = r.habitRate {
            let pct = Int((rate * 100).rounded())
            if let d = r.habitRateDelta, abs(d) >= 0.05 {
                parts.append("Cumpliste el \(pct) % de tus hábitos, \(d > 0 ? "mejor" : "peor") que la semana pasada.")
            } else {
                parts.append("Cumpliste el \(pct) % de tus hábitos.")
            }
        }
        if r.workouts >= r.workoutGoal && r.workoutGoal > 0 {
            parts.append("Objetivo de entrenos cumplido (\(r.workouts)/\(r.workoutGoal)).")
        } else if r.workouts > 0 {
            parts.append("\(r.workouts) de \(r.workoutGoal) entrenos.")
        } else {
            parts.append("Esta semana no has entrenado.")
        }
        if r.trackedNights >= 3 {
            if r.regularNights * 10 >= r.trackedNights * 7 {
                parts.append("Te acostaste a tu hora \(r.regularNights) de \(r.trackedNights) noches.")
            } else {
                parts.append("Solo \(r.regularNights) de \(r.trackedNights) noches a tu hora: un horario fijo mejora el sueño.")
            }
        }
        if let d = r.restingHRDelta, d >= 3 {
            parts.append("Tu pulso en reposo ha subido \(d) lpm: dale algo más de descanso al cuerpo.")
        }
        if let w = r.weakest {
            parts.append("Para la próxima: dale prioridad a «\(w.habit.name)» (\(w.done)/\(w.due)).")
        } else if let s = r.avgSleep, s < 420 {
            parts.append("Duermes \(s.hoursMinutes) de media: prueba a acostarte 30 min antes.")
        }
        return parts.joined(separator: " ")
    }

    /// Guarda la revisión de la semana y la intención de la siguiente.
    func saveWeeklyReview(week: Date, wentWell: String, toChange: String, nextIntention: String, now: Date = Date()) {
        updateWeek(week) {
            $0.wentWell = wentWell
            $0.toChange = toChange
            $0.reviewedAt = now
        }
        updateWeek(week.startOfWeek.adding(days: 7)) { $0.intention = nextIntention }
        scheduleWeeklyReviewReminder(now: now)
    }

    // MARK: Aviso del domingo

    /// Hora del aviso: domingo a las 19:00.
    static let weeklyReminderHour = 19

    /// Cuándo avisar de la revisión: este domingo a las 19:00 si la semana
    /// aún no está revisada y no ha pasado la hora; si no, el domingo siguiente.
    /// nil si el aviso está desactivado.
    func nextWeeklyReviewReminder(now: Date = Date()) -> Date? {
        guard data.weeklyReviewReminder else { return nil }
        func sunday(_ weekStart: Date) -> Date {
            Calendar.app.date(bySettingHour: Self.weeklyReminderHour, minute: 0, second: 0,
                              of: weekStart.adding(days: 6))!
        }
        let thisWeek = now.startOfWeek
        if weekNote(thisWeek).reviewedAt == nil, now < sunday(thisWeek) { return sunday(thisWeek) }
        return sunday(thisWeek.adding(days: 7))
    }

    func scheduleWeeklyReviewReminder(now: Date = Date()) {
        guard storage == .documents else { return }
        NotificationService.scheduleWeeklyReview(at: nextWeeklyReviewReminder(now: now))
    }
}
