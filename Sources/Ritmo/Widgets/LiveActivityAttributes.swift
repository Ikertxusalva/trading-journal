#if canImport(ActivityKit) && os(iOS)
import ActivityKit
import Foundation

// MARK: - Actividad en directo (pantalla de bloqueo y Dynamic Island)
//
// Se compila en la app y en la extensión de widgets. Una sola forma para los
// tres temporizadores de Life OS: entreno (con el descanso entre series),
// sesión de foco y desconexión de DetoxM.

struct LifeOSActivityAttributes: ActivityAttributes {
    enum Kind: String, Codable, Hashable { case workout, focus, detox }

    struct ContentState: Codable, Hashable {
        /// «Torso · Fuerza», «Foco», «Desconexión».
        var title: String
        /// «Siguiente: Press banca», «3 de 12 series»…
        var subtitle: String
        /// Inicio del entreno o de la sesión (para el tiempo transcurrido).
        var start: Date
        /// Fin de la cuenta atrás (descanso, foco u objetivo de desconexión). nil = solo tiempo transcurrido.
        var end: Date?
        /// Etiqueta de la cuenta atrás: «Descanso», «Quedan»…
        var countdownLabel: String?
        /// Progreso del entreno (series hechas / totales), 0…1.
        var progress: Double?
    }

    var kind: Kind
}

extension LifeOSActivityAttributes.Kind {
    var symbol: String {
        switch self {
        case .workout: "dumbbell.fill"
        case .focus: "scope"
        case .detox: "leaf.fill"
        }
    }

    var deepLink: URL {
        switch self {
        case .workout: URL(string: "ritmo://workout")!
        case .focus: URL(string: "ritmo://home")!
        case .detox: URL(string: "ritmo://health")!
        }
    }
}
#endif
