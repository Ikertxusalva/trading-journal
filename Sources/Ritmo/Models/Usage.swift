import Foundation

// MARK: - DetoxM: métricas de uso del móvil

/// Cómo cuenta una app para la productividad.
enum AppCategory: String, Codable, CaseIterable, Identifiable {
    case productive, neutral, unproductive
    var id: String { rawValue }

    var title: String {
        switch self {
        case .productive: "Productiva"
        case .neutral: "Neutral"
        case .unproductive: "Improductiva"
        }
    }

    var icon: String {
        switch self {
        case .productive: "arrow.up.right"
        case .neutral: "minus"
        case .unproductive: "arrow.down.right"
        }
    }
}

/// Tiempo de uso de una app en un día.
struct AppUsage: Codable, Identifiable, Hashable {
    /// Identificador estable (nombre o bundle ID).
    var id: String
    var name: String
    var seconds: Int
    var pickups: Int = 0
    var notifications: Int = 0
    /// Categoría sugerida; la del usuario (AppData.appCategories) tiene prioridad.
    var suggested: AppCategory = .neutral
}

/// Segundos de uso en una hora del día, separados por categoría.
struct HourUsage: Codable, Hashable {
    var productive = 0
    var neutral = 0
    var unproductive = 0
    var total: Int { productive + neutral + unproductive }
}

/// Resumen de uso de un día.
struct UsageDay: Codable, Hashable {
    @LossyList var apps: [AppUsage] = []
    /// 24 entradas, una por hora.
    var hourly: [HourUsage] = Array(repeating: HourUsage(), count: 24)
    var pickups = 0
    var firstPickup: Date? = nil
    var totalSeconds: Int { apps.reduce(0) { $0 + $1.seconds } }
}

/// Bloque de desconexión iniciado por el usuario ("Tiempo sin móvil" consciente).
struct DetoxSession: Codable, Identifiable, Hashable {
    var id = UUID()
    var start: Date
    var end: Date?
    var goalMinutes: Int
    var duration: TimeInterval { (end ?? Date()).timeIntervalSince(start) }
    var reachedGoal: Bool { duration >= Double(goalMinutes * 60) }
}

extension Int {
    /// 4380 s → "1h 13m"; 2985 → "49m 45s"; 3 → "3s".
    var usageText: String {
        let h = self / 3600, m = (self % 3600) / 60, s = self % 60
        if h > 0 { return "\(h)h \(m)m" }
        if m > 0 { return "\(m)m \(s)s" }
        return "\(s)s"
    }

    /// Versión larga para cifras protagonistas: "2h 56min".
    var usageLong: String {
        let h = self / 3600, m = (self % 3600) / 60
        if h > 0 { return "\(h)h \(m)min" }
        return "\(m)min"
    }
}
