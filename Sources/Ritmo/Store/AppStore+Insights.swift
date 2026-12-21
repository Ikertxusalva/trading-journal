import Foundation

// MARK: - Relaciones entre tus datos
//
// Cruza hábitos, sueño, entrenos y uso del móvil de los últimos 30 días y
// devuelve frases como «Los días que meditas duermes 35 min más». Es una
// comparación sencilla de medias entre días «con» y «sin», no una prueba
// estadística: solo se muestra si hay días suficientes en los dos grupos y la
// diferencia es clara.

struct Insight: Identifiable, Hashable {
    enum Kind: String { case habitSleep, workoutSleep, phoneSleep, readinessVolume, sleepHabits }

    var id: String
    var kind: Kind
    var icon: String
    var text: String
    /// «Según 12 días con y 14 sin».
    var detail: String
    /// true si la relación es buena para ti (se pinta en verde).
    var positive: Bool
    /// Tamaño del efecto normalizado (para ordenar: más alto, más claro).
    var strength: Double
}

extension AppStore {
    /// Días mínimos en cada grupo para sacar una conclusión.
    nonisolated static let insightMinDays = 4

    /// Relaciones encontradas en los últimos `days` días, de más a menos clara.
    func insights(now: Date = Date(), days: Int = 30) -> [Insight] {
        let today = now.startOfDay
        let range = (1...days).map { today.adding(days: -$0) }   // días ya terminados
        let health = data.health

        /// Sueño de la noche que empieza el día `d` (termina el día siguiente).
        func sleepAfter(_ d: Date) -> Double? {
            guard let m = health?.day(d.adding(days: 1))?.sleepMinutes, m > 0 else { return nil }
            return Double(m)
        }
        /// Sueño de la noche anterior al día `d`.
        func sleepBefore(_ d: Date) -> Double? {
            guard let m = health?.day(d)?.sleepMinutes, m > 0 else { return nil }
            return Double(m)
        }

        var out: [Insight] = []

        // 1. Cada hábito → sueño de esa noche.
        for habit in data.habits {
            let start = habitStart(habit).startOfDay
            let pairs: [(Bool, Double)] = range.compactMap { d in
                guard d >= start, isHabitDue(habit, on: d), let s = sleepAfter(d) else { return nil }
                return (habitValue(habit, on: d) >= max(habit.target, 1), s)
            }
            if let c = Self.compare(pairs), abs(c.diff) >= 20 {
                let mins = Int(abs(c.diff).rounded())
                out.append(Insight(
                    id: "habit-sleep-\(habit.id.uuidString)", kind: .habitSleep, icon: "moon.stars.fill",
                    text: "Los días que cumples «\(habit.name)» duermes \(mins) min \(c.diff > 0 ? "más" : "menos")",
                    detail: Self.detail(c), positive: c.diff > 0, strength: abs(c.diff) / 60))
            }
        }

        // 2. Entrenar → sueño de esa noche.
        let trained = Set(data.sessions.map { DayKey.of($0.start) })
        let workoutPairs: [(Bool, Double)] = range.compactMap { d in
            sleepAfter(d).map { (trained.contains(DayKey.of(d)), $0) }
        }
        if !trained.isEmpty, let c = Self.compare(workoutPairs), abs(c.diff) >= 20 {
            let mins = Int(abs(c.diff).rounded())
            out.append(Insight(
                id: "workout-sleep", kind: .workoutSleep, icon: "dumbbell.fill",
                text: "Los días que entrenas duermes \(mins) min \(c.diff > 0 ? "más" : "menos")",
                detail: Self.detail(c), positive: c.diff > 0, strength: abs(c.diff) / 60))
        }

        // 3. Uso del móvil → sueño de esa noche (por encima o por debajo de tu mediana).
        let phone: [(Date, Int)] = range.compactMap { d in
            let s = detoxSummary(on: d)
            return s.hasData ? (d, s.total) : nil
        }
        if phone.count >= Self.insightMinDays * 2 {
            let median = phone.map(\.1).sorted()[phone.count / 2]
            let pairs: [(Bool, Double)] = phone.compactMap { d, total in
                sleepAfter(d).map { (total > median, $0) }
            }
            if let c = Self.compare(pairs), abs(c.diff) >= 20 {
                let mins = Int(abs(c.diff).rounded())
                let hours = Double(median) / 3600
                out.append(Insight(
                    id: "phone-sleep", kind: .phoneSleep, icon: "iphone",
                    text: "Con más de \(String(format: "%.1f", hours).replacingOccurrences(of: ".", with: ",")) h de móvil duermes \(mins) min \(c.diff > 0 ? "más" : "menos")",
                    detail: Self.detail(c), positive: c.diff > 0, strength: abs(c.diff) / 60))
            }
        }

        // 4. Preparación → peso movido en el entreno.
        if let health {
            // Cada entreno se compara con la media de esa misma rutina: así no se
            // mezcla un día de pierna con uno de brazos.
            let recent = data.sessions.filter { $0.start >= today.adding(days: -days) && $0.volume > 0 }
            let byRoutine = Dictionary(grouping: recent) { $0.templateID?.uuidString ?? $0.name }
            let pairs: [(Bool, Double)] = byRoutine.values.filter { $0.count >= 2 }.flatMap { group -> [(Bool, Double)] in
                // Mediana de la rutina; los entrenos a medias (menos de la mitad) no cuentan.
                let sorted = group.map(\.volume).sorted()
                let median = sorted[sorted.count / 2]
                return group.compactMap { s in
                    let ratio = s.volume / median
                    guard ratio >= 0.5 else { return nil }
                    return health.readiness(on: s.start).map { ($0 >= 75, ratio) }
                }
            }
            if let c = Self.compare(pairs, min: 3), c.no > 0 {
                let pct = (c.yesMean - c.no) / c.no * 100
                if abs(pct) >= 5 {
                    out.append(Insight(
                        id: "readiness-volume", kind: .readinessVolume, icon: "bolt.heart.fill",
                        text: "Con preparación de 75 o más mueves un \(Int(abs(pct).rounded())) % \(pct > 0 ? "más" : "menos") de peso",
                        detail: "Según \(c.yesCount) entrenos con y \(c.noCount) sin",
                        positive: pct > 0, strength: abs(pct) / 20))
                }
            }
        }

        // 5. Dormir 7 h o más → hábitos cumplidos al día siguiente.
        let habitPairs: [(Bool, Double)] = range.compactMap { d in
            guard let s = sleepBefore(d), let rate = habitCompletion(on: d) else { return nil }
            return (s >= 420, rate * 100)
        }
        if let c = Self.compare(habitPairs), abs(c.diff) >= 10 {
            out.append(Insight(
                id: "sleep-habits", kind: .sleepHabits, icon: "checkmark.seal.fill",
                text: "Cuando duermes 7 h o más cumples un \(Int(abs(c.diff).rounded())) % \(c.diff > 0 ? "más" : "menos") de hábitos",
                detail: Self.detail(c), positive: c.diff > 0, strength: abs(c.diff) / 20))
        }

        return out.sorted { $0.strength > $1.strength }
    }

    struct Comparison {
        var yesMean: Double
        var no: Double
        var yesCount: Int
        var noCount: Int
        var diff: Double { yesMean - no }
    }

    /// Medias de los días «con» y «sin». nil si algún grupo tiene pocos días.
    static func compare(_ pairs: [(Bool, Double)], min: Int = insightMinDays) -> Comparison? {
        let yes = pairs.filter(\.0).map(\.1), no = pairs.filter { !$0.0 }.map(\.1)
        guard yes.count >= min, no.count >= min else { return nil }
        return Comparison(yesMean: yes.reduce(0, +) / Double(yes.count), no: no.reduce(0, +) / Double(no.count),
                          yesCount: yes.count, noCount: no.count)
    }

    private static func detail(_ c: Comparison) -> String {
        "Según \(c.yesCount) días con y \(c.noCount) sin"
    }
}
