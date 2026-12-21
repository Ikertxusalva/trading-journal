import Foundation

/// Periodo del informe semanal.
enum ReportPeriod: String, CaseIterable, Identifiable {
    case week, month, year
    var id: String { rawValue }
    var title: String {
        switch self {
        case .week: "Semana"
        case .month: "Mes"
        case .year: "Año"
        }
    }
}

/// Una barra del informe.
struct ReportBar: Identifiable, Hashable {
    var id: String { label + "\(index)" }
    var index: Int
    var label: String
    var value: Double
    var isCurrent: Bool
}

/// Resumen del periodo para "Tu semana".
struct PeriodReport {
    var title: String
    var subtitle: String
    var metricName: String
    var metricUnit: String
    var average: Double
    var delta: Double?
    var bars: [ReportBar]
    var workouts: Int
    var workoutGoal: Int
    var workoutsDelta: Int
    var weightDelta: Double?
    var avgSleep: Int?
    var sleepDelta: Int?
    var avgKcal: Int?
    var kcalDelta: Int?
}

extension AppStore {
    // MARK: Salud

    var health: HealthSnapshot? { data.health }

    /// Rellena 30 días de datos de salud de ejemplo (para probar sin HealthKit).
    func loadDemoHealth() {
        let today = Date().startOfDay
        var days: [HealthDay] = []
        // En el ejemplo, meditar ayuda a dormir: así «Lo que te funciona» tiene algo que enseñar.
        let meditate = data.habits.first { $0.name == "Meditar" }
        for i in (0..<30).reversed() {
            let d = today.adding(days: -i)
            let wave = sin(Double(i) * 0.9)
            let calm = meditate.map { habitValue($0, on: d.adding(days: -1)) >= $0.target } ?? false
            let sleep = 420 + Int(wave * 45) + (i % 7 == 1 ? -70 : 0) + (i == 0 ? 18 : 0) + (calm ? 35 : 0)
            let steps = 7200 + Int(cos(Double(i) * 1.3) * 2600) + (i % 6 == 0 ? 2500 : 0)
            var day = HealthDay(date: d, steps: i == 0 ? 6420 : max(2100, steps), sleepMinutes: sleep,
                                activeKcal: 380 + Int(wave * 120) + (i % 2 == 0 ? 140 : 0),
                                restingHR: 56 + wave * 2.5 - (i == 0 ? 1.5 : 0),
                                hrv: 58 - wave * 7 + (i == 0 ? 6 : 0))
            // Fases: ~15 % profundo, ~23 % REM, el resto ligero.
            day.sleepDeep = Int(Double(sleep) * (0.15 + wave * 0.02))
            day.sleepREM = Int(Double(sleep) * 0.23)
            day.sleepCore = sleep - (day.sleepDeep ?? 0) - (day.sleepREM ?? 0)
            day.sleepAwake = 12 + Int(abs(wave) * 18)
            let bed = Calendar.app.date(bySettingHour: 23, minute: 10, second: 0, of: d.adding(days: -1))!
                .addingTimeInterval(Double(Int(wave * 35) + (i % 7 == 1 ? 70 : 0)) * 60)
            day.bedtime = bed
            day.wakeTime = bed.addingTimeInterval(Double(sleep + (day.sleepAwake ?? 0)) * 60)
            day.spo2 = 96.5 + wave * 0.8
            day.respiratoryRate = 14.2 + wave * 0.6
            day.wristTemp = 35.9 + sin(Double(i) * 0.4) * 0.18
            day.heartAvg = 71 + wave * 4
            day.heartMin = 50 + wave * 2
            day.heartMax = 128 + Double(i % 3) * 18
            day.walkingHR = 96 + wave * 3
            day.hrRecovery = i % 2 == 0 ? 27 + wave * 4 : nil
            days.append(day)
        }
        data.health = HealthSnapshot(updated: Date(), days: days,
                                     weightKg: data.bodyWeights.last?.kg ?? 77.8,
                                     weightDelta30: -0.6, vo2Max: 44.2,
                                     source: HealthSnapshot.demoSource,
                                     devices: ["Apple Watch"],
                                     heartEvents: HeartEvents(high: 1, low: 0, irregular: 0))
    }

    func readinessToday() -> Int? { data.health?.readiness(on: Date()) }

    func connectHealth() async -> String? {
        if let error = await HealthService.requestAuthorization(writeWorkouts: data.saveWorkoutsToHealth) { return error }
        data.healthLinked = true
        await refreshHealth()
        return nil
    }

    func refreshHealth() async {
        guard data.healthLinked, HealthService.isAvailable else { return }
        var snap = await HealthService.fetchSnapshot()
        // Si iOS no devolvió nada (permiso denegado o sin datos), mantenemos lo
        // anterior, también los datos de ejemplo que hayas elegido ver.
        if snap.days.allSatisfy({ $0.steps == 0 && $0.sleepMinutes == 0 && $0.restingHR == nil }),
           let old = data.health {
            // Los de ejemplo se vuelven a generar para que lleguen hasta hoy.
            if old.source == HealthSnapshot.demoSource {
                loadDemoHealth()
                return
            }
            snap = old
        }
        data.health = snap
        scheduleBedtimeReminder()
        await syncWorkoutsToHealth()
    }

    // MARK: Informe semanal / mensual / anual

    func report(_ period: ReportPeriod, now: Date = Date()) -> PeriodReport {
        let cal = Calendar.app
        let health = data.health
        let useReadiness = health.map { h in h.days.contains { h.readiness(on: $0.date) != nil } } ?? false

        // Valor diario de la métrica principal.
        func dayValue(_ d: Date) -> Double? {
            if useReadiness, let r = health?.readiness(on: d) { return Double(r) }
            if useReadiness { return nil }
            let mins = data.sessions.filter { $0.start.isSameDay(d) }.reduce(0.0) { $0 + $1.duration / 60 }
            return mins
        }
        func avg(_ xs: [Double]) -> Double { xs.isEmpty ? 0 : xs.reduce(0, +) / Double(xs.count) }

        var bars: [ReportBar] = []
        var current: [Double] = [], previous: [Double] = []
        var range: (Date, Date)
        var prevRange: (Date, Date)
        switch period {
        case .week:
            let start = now.startOfWeek
            range = (start, start.adding(days: 7))
            prevRange = (start.adding(days: -7), start)
            let letters = ["L", "M", "X", "J", "V", "S", "D"]
            for i in 0..<7 {
                let d = start.adding(days: i)
                let v = d > now ? nil : dayValue(d)
                if let v { current.append(v) }
                bars.append(ReportBar(index: i, label: letters[i], value: v ?? 0, isCurrent: d.isSameDay(now)))
            }
            for i in 0..<7 { if let v = dayValue(start.adding(days: i - 7)) { previous.append(v) } }
        case .month:
            let start = now.startOfMonth
            let next = cal.date(byAdding: .month, value: 1, to: start)!
            range = (start, next)
            prevRange = (cal.date(byAdding: .month, value: -1, to: start)!, start)
            // Una barra por semana del mes.
            var w = start.startOfWeek, i = 0
            while w < next {
                let vals = (0..<7).map { w.adding(days: $0) }.filter { $0 >= start && $0 < next && $0 <= now }.compactMap(dayValue)
                bars.append(ReportBar(index: i, label: "S\(i + 1)", value: avg(vals), isCurrent: now >= w && now < w.adding(days: 7)))
                current += vals
                w = w.adding(days: 7); i += 1
            }
            var d = prevRange.0
            while d < prevRange.1 { if let v = dayValue(d) { previous.append(v) }; d = d.adding(days: 1) }
        case .year:
            let comps = cal.dateComponents([.year], from: now)
            let start = cal.date(from: comps)!
            range = (start, cal.date(byAdding: .year, value: 1, to: start)!)
            prevRange = (cal.date(byAdding: .year, value: -1, to: start)!, start)
            let letters = ["E", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]
            for m in 0..<12 {
                let ms = cal.date(byAdding: .month, value: m, to: start)!
                let me = cal.date(byAdding: .month, value: 1, to: ms)!
                var vals: [Double] = []
                var d = ms
                while d < me && d <= now { if let v = dayValue(d) { vals.append(v) }; d = d.adding(days: 1) }
                current += vals
                bars.append(ReportBar(index: m, label: letters[m], value: avg(vals), isCurrent: now >= ms && now < me))
            }
        }

        // Entrenos
        let sessionsIn = { (r: (Date, Date)) in self.data.sessions.filter { $0.start >= r.0 && $0.start < r.1 }.count }
        let workouts = sessionsIn(range)
        let workoutsPrev = sessionsIn(prevRange)
        let goal: Int = {
            switch period {
            case .week: return data.weeklyWorkoutGoal
            case .month: return data.weeklyWorkoutGoal * 4
            case .year: return data.weeklyWorkoutGoal * 52
            }
        }()

        // Peso: diferencia dentro del periodo.
        let weights = data.bodyWeights.filter { $0.date >= range.0 && $0.date < range.1 }.sorted { $0.date < $1.date }
        let weightDelta = weights.count > 1 ? weights.last!.kg - weights.first!.kg : nil

        // Sueño y kcal (Salud)
        func healthAvg(_ r: (Date, Date), _ f: (HealthDay) -> Int) -> Int? {
            let xs = (health?.days ?? []).filter { $0.date >= r.0 && $0.date < r.1 && $0.date <= now }.map(f).filter { $0 > 0 }
            return xs.isEmpty ? nil : xs.reduce(0, +) / xs.count
        }
        let sleep = healthAvg(range, \.sleepMinutes), sleepPrev = healthAvg(prevRange, \.sleepMinutes)
        let kcal = healthAvg(range, \.activeKcal), kcalPrev = healthAvg(prevRange, \.activeKcal)

        let rangeText: String = {
            switch period {
            case .week:
                let a = range.0, b = range.1.adding(days: -1)
                return "\(a.formatted("d")) – \(b.formatted("dMMM"))"
            case .month: return range.0.formatted("MMMMyyyy").sentenceCased
            case .year: return range.0.formatted("yyyy")
            }
        }()
        let streak = workoutStreakWeeks()
        let average = avg(current)
        return PeriodReport(
            title: period == .week ? "Tu semana" : (period == .month ? "Tu mes" : "Tu año"),
            subtitle: "\(rangeText) · racha de \(streak) \(streak == 1 ? "semana" : "semanas")",
            metricName: useReadiness ? "Preparación media" : "Minutos de entreno al día",
            metricUnit: useReadiness ? "" : "min",
            average: average,
            delta: previous.isEmpty ? nil : average - avg(previous),
            bars: bars,
            workouts: workouts, workoutGoal: goal, workoutsDelta: workouts - workoutsPrev,
            weightDelta: weightDelta,
            avgSleep: sleep, sleepDelta: sleep.flatMap { s in sleepPrev.map { s - $0 } },
            avgKcal: kcal, kcalDelta: kcal.flatMap { k in kcalPrev.map { k - $0 } })
    }

    /// Consejo semanal basado en reglas sencillas (sin IA ni conexión).
    func coachInsight(_ r: PeriodReport) -> String {
        var parts: [String] = []
        let name = data.userName.isEmpty ? "" : ", \(data.userName)"
        if r.workouts >= r.workoutGoal {
            parts.append("¡Objetivo de entrenos cumplido\(name)!")
        } else if r.workouts > 0 {
            parts.append("Llevas \(r.workouts) de \(r.workoutGoal) entrenos\(name).")
        } else {
            parts.append("Aún no has entrenado en este periodo\(name).")
        }
        if let s = r.avgSleep {
            if s < 420 { parts.append("Duermes de media \(s.hoursMinutes): intenta acostarte 30 min antes.") }
            else if let d = r.sleepDelta, d > 10 { parts.append("Has ganado \(d) min de sueño: se nota en tu recuperación.") }
        }
        if let today = readinessToday() {
            parts.append(today >= 80 ? "Hoy estás fresco: buen día para subir peso." :
                         today < 60 ? "Hoy toca suave: movilidad o cardio ligero." : "Hoy, entreno moderado.")
        }
        if let w = r.weightDelta, abs(w) >= 0.2 {
            parts.append("Peso \(w > 0 ? "+" : "")\(String(format: "%.1f", w)) kg en el periodo.")
        }
        return parts.joined(separator: " ")
    }
}

// MARK: - Aviso para irte a dormir

extension AppStore {
    /// Minutos de antelación del aviso.
    static let bedtimeLead = 30

    /// Hora del aviso (30 min antes de tu hora media de acostarte en las
    /// últimas 7 noches). nil si está desactivado, no hay datos reales de Salud
    /// o hay menos de 3 noches con hora de acostarse.
    func bedtimeReminderTime(now: Date = Date()) -> (hour: Int, minute: Int)? {
        guard data.bedtimeReminder, let h = data.health, h.source != HealthSnapshot.demoSource,
              let usual = h.usualBedtime(before: now) else { return nil }
        return HealthSnapshot.clockTime(minutesAfterNoon: usual - Double(Self.bedtimeLead))
    }

    func scheduleBedtimeReminder(now: Date = Date()) {
        guard storage == .documents else { return }
        NotificationService.scheduleBedtime(at: bedtimeReminderTime(now: now))
    }
}
