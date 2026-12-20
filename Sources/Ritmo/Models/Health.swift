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
}

/// Instantánea de salud: últimos 30 días + valores más recientes.
struct HealthSnapshot: Codable, Hashable {
    var updated: Date = Date()
    var days: [HealthDay] = []          // ordenados de más antiguo a más reciente
    var weightKg: Double? = nil
    var weightDelta30: Double? = nil
    var vo2Max: Double? = nil
    var source: String = "Salud"

    static let demoSource = "Datos de ejemplo"

    var today: HealthDay? { days.last { $0.date.isSameDay(Date()) } ?? days.last }

    func day(_ date: Date) -> HealthDay? { days.first { $0.date.isSameDay(date) } }

    /// Media de una métrica en los días previos (línea base personal).
    func baseline(_ key: KeyPath<HealthDay, Double?>, before date: Date, days n: Int = 30) -> Double? {
        let values = days.filter { $0.date < date.startOfDay && $0.date >= date.adding(days: -n) }.compactMap { $0[keyPath: key] }
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    /// Preparación 0–100: sueño (40 %), VFC frente a tu media (30 %) y
    /// frecuencia en reposo frente a tu media (30 %). Es una estimación
    /// orientativa, no un dato médico.
    func readiness(on date: Date) -> Int? {
        guard let d = day(date) else { return nil }
        var score = 0.0, weight = 0.0
        if d.sleepMinutes > 0 {
            score += min(1, Double(d.sleepMinutes) / 480) * 40; weight += 40
        }
        if let hrv = d.hrv, let base = baseline(\.hrv, before: date) {
            score += min(1, max(0, 0.5 + (hrv - base) / base)) * 30; weight += 30
        }
        if let rhr = d.restingHR, let base = baseline(\.restingHR, before: date) {
            score += min(1, max(0, 0.5 + (base - rhr) / base * 4)) * 30; weight += 30
        }
        guard weight > 0 else { return nil }
        return Int((score / weight * 100).rounded())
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
