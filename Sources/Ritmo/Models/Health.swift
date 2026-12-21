import Foundation

// MARK: - Salud (datos de HealthKit)

/// Un día de datos de salud.
struct HealthDay: Codable, Hashable, Identifiable {
    var id: String { DayKey.of(date) }
    var date: Date
    var steps: Int = 0
    var sleepMinutes: Int = 0
    var activeKcal: Int = 0
    var restingHR: Double? = nil
    var hrv: Double? = nil

    // Sueño por fases (minutos), de la noche que termina este día.
    var sleepDeep: Int? = nil
    var sleepREM: Int? = nil
    var sleepCore: Int? = nil
    var sleepAwake: Int? = nil
    var bedtime: Date? = nil
    var wakeTime: Date? = nil

    // Constantes nocturnas.
    var spo2: Double? = nil              // %
    var respiratoryRate: Double? = nil   // rpm
    var wristTemp: Double? = nil         // °C (absoluta; se muestra frente a tu media)

    // Corazón durante el día.
    var heartAvg: Double? = nil
    var heartMin: Double? = nil
    var heartMax: Double? = nil
    var walkingHR: Double? = nil
    var hrRecovery: Double? = nil        // lpm que baja el pulso 1 min después de entrenar

    /// ¿Hay fases de sueño (reloj o pulsera que las mida)?
    var hasStages: Bool { (sleepDeep ?? 0) + (sleepREM ?? 0) + (sleepCore ?? 0) > 0 }
}

/// Avisos del corazón registrados por el reloj en los últimos 30 días.
struct HeartEvents: Codable, Hashable {
    var high = 0
    var low = 0
    var irregular = 0
    var total: Int { high + low + irregular }
}

/// Instantánea de salud: últimos 30 días + valores más recientes.
struct HealthSnapshot: Codable, Hashable {
    var updated: Date = Date()
    var days: [HealthDay] = []          // ordenados de más antiguo a más reciente
    var weightKg: Double? = nil
    var weightDelta30: Double? = nil
    var vo2Max: Double? = nil
    var source: String = "Salud"
    /// Aparatos que han guardado sueño o pulso (Apple Watch, Garmin, Oura…).
    var devices: [String]? = nil
    var heartEvents: HeartEvents? = nil

    static let demoSource = "Datos de ejemplo"

    var today: HealthDay? { days.last { $0.date.isSameDay(Date()) } ?? days.last }

    func day(_ date: Date) -> HealthDay? { days.first { $0.date.isSameDay(date) } }

    /// Media de una métrica en los días previos (línea base personal).
    func baseline(_ key: KeyPath<HealthDay, Double?>, before date: Date, days n: Int = 30) -> Double? {
        let values = days.filter { $0.date < date.startOfDay && $0.date >= date.adding(days: -n) }.compactMap { $0[keyPath: key] }
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    /// Preparación 0–100: calidad del sueño (40 %), VFC frente a tu media (30 %),
    /// frecuencia en reposo frente a tu media (30 %) y señales nocturnas
    /// (temperatura de la muñeca y respiración, 10 %). Es una estimación
    /// orientativa, no un dato médico.
    func readiness(on date: Date) -> Int? {
        guard let d = day(date) else { return nil }
        var score = 0.0, weight = 0.0
        if let sleep = sleepScore(on: date) {
            score += Double(sleep) / 100 * 40; weight += 40
        }
        if let hrv = d.hrv, let base = baseline(\.hrv, before: date) {
            score += min(1, max(0, 0.5 + (hrv - base) / base)) * 30; weight += 30
        }
        if let rhr = d.restingHR, let base = baseline(\.restingHR, before: date) {
            score += min(1, max(0, 0.5 + (base - rhr) / base * 4)) * 30; weight += 30
        }
        if let n = nightSignalScore(on: date) {
            score += n * 10; weight += 10
        }
        guard weight > 0 else { return nil }
        return Int((score / weight * 100).rounded())
    }

    /// Diferencia de temperatura de la muñeca (°C) y de respiración (rpm)
    /// frente a tu media de los 30 días anteriores.
    func nightSignals(on date: Date) -> (temp: Double?, resp: Double?) {
        guard let d = day(date) else { return (nil, nil) }
        let temp = d.wristTemp.flatMap { t in baseline(\.wristTemp, before: date).map { t - $0 } }
        let resp = d.respiratoryRate.flatMap { r in baseline(\.respiratoryRate, before: date).map { r - $0 } }
        return (temp, resp)
    }

    /// 1 = noche normal; baja si la temperatura sube más de 0,2 °C o la
    /// respiración más de 0,5 rpm sobre tu media (posible enfermedad o
    /// cansancio). nil sin esos datos.
    func nightSignalScore(on date: Date) -> Double? {
        let s = nightSignals(on: date)
        guard s.temp != nil || s.resp != nil else { return nil }
        let tempPenalty = s.temp.map { min(1, max(0, ($0 - 0.2) / 0.6)) } ?? 0
        let respPenalty = s.resp.map { min(1, max(0, ($0 - 0.5) / 2)) } ?? 0
        return 1 - max(tempPenalty, respPenalty)
    }

    /// Aviso corto si las señales nocturnas se salen de lo normal.
    func nightSignalWarning(on date: Date) -> String? {
        let s = nightSignals(on: date)
        if let t = s.temp, t >= 0.5 { return String(format: "Temperatura +%.1f °C", t) }
        if let r = s.resp, r >= 1.5 { return String(format: "Respiración +%.1f rpm", r) }
        return nil
    }

    /// Hora media de acostarse en las últimas noches, en minutos desde las 12:00.
    /// nil con menos de 3 noches registradas.
    func usualBedtime(before date: Date, nights n: Int = 7) -> Double? {
        let xs = days.filter { $0.date <= date.startOfDay && $0.date > date.adding(days: -n - 1) }
            .compactMap(\.bedtime).map(Self.minutesAfterNoon)
        guard xs.count >= 3 else { return nil }
        return xs.reduce(0, +) / Double(xs.count)
    }

    /// Hora y minuto (reloj de 24 h) a partir de minutos desde las 12:00.
    static func clockTime(minutesAfterNoon m: Double) -> (hour: Int, minute: Int) {
        let total = (Int(m.rounded()) + 720) % 1440
        return (total / 60, total % 60)
    }

    /// Puntuación de sueño 0–100: duración (50), regularidad de la hora de
    /// acostarse frente a la semana anterior (30) y despertares (20).
    /// Estimación propia, inspirada en la de Apple.
    func sleepScore(on date: Date) -> Int? {
        guard let d = day(date), d.sleepMinutes > 0 else { return nil }
        var score = min(1, Double(d.sleepMinutes) / 480) * 50
        var weight = 50.0
        if let bed = d.bedtime {
            let prev = days.filter { $0.date < date.startOfDay && $0.date >= date.adding(days: -7) }
                .compactMap(\.bedtime).map(Self.minutesAfterNoon)
            if !prev.isEmpty {
                let avg = prev.reduce(0, +) / Double(prev.count)
                let diff = abs(Self.minutesAfterNoon(bed) - avg)
                score += max(0, 1 - diff / 120) * 30   // 2 h de diferencia = 0
                weight += 30
            }
        }
        if let awake = d.sleepAwake {
            score += max(0, 1 - Double(awake) / 60) * 20  // 1 h despierto = 0
            weight += 20
        }
        return Int((score / weight * 100).rounded())
    }

    static func sleepScoreLabel(_ value: Int) -> String {
        switch value {
        case 85...: "Excelente"
        case 70..<85: "Buena"
        case 50..<70: "Regular"
        default: "Baja"
        }
    }

    /// Minutos desde las 12:00, para comparar horas de acostarse que cruzan medianoche.
    static func minutesAfterNoon(_ date: Date) -> Double {
        let c = Calendar.app.dateComponents([.hour, .minute], from: date)
        let m = Double((c.hour ?? 0) * 60 + (c.minute ?? 0))
        return m >= 720 ? m - 720 : m + 720
    }

    static func readinessLabel(_ value: Int) -> String {
        switch value {
        case 80...: "Listo para apretar"
        case 60..<80: "Entreno moderado"
        default: "Prioriza recuperar"
        }
    }
}

extension Int {
    /// Minutos → "7h 40m".
    var hoursMinutes: String { "\(self / 60)h \(self % 60)m" }
}
