import Foundation
#if canImport(FamilyControls)
import FamilyControls
#endif

/// Puente con "Tiempo de uso" de iOS (API Screen Time de Apple).
///
/// Cómo funciona en iOS:
/// 1. La app pide permiso con FamilyControls (`.individual`). Requiere el
///    entitlement `com.apple.developer.family-controls`, que Apple concede a
///    cuentas de desarrollador de pago (la variante de distribución se solicita aparte).
/// 2. Los minutos por app solo se pueden leer dentro de una extensión
///    `DeviceActivityReport`, que pinta su propia vista: por privacidad, iOS no
///    deja que la app principal lea las cifras.
///
/// Por eso DetoxM separa la interfaz (`DetoxDashboard`, que recibe un `UsageDay`)
/// del origen de datos: la misma vista puede vivir en la extensión con datos
/// reales, y en la app con datos registrados o de ejemplo.
@MainActor
enum ScreenTimeService {
    enum Status { case notDetermined, approved, denied, unavailable }

    static var status: Status {
        #if canImport(FamilyControls)
        switch AuthorizationCenter.shared.authorizationStatus {
        case .approved: return .approved
        case .denied: return .denied
        default: return .notDetermined
        }
        #else
        return .unavailable
        #endif
    }

    /// Pide permiso de Tiempo de uso. Devuelve `nil` si ha ido bien o un
    /// mensaje legible si no (por ejemplo, falta el entitlement).
    static func requestAuthorization() async -> String? {
        #if canImport(FamilyControls)
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            return nil
        } catch {
            return "iOS no ha concedido el acceso a Tiempo de uso. Esta compilación necesita el permiso Family Controls de Apple (cuenta de desarrollador de pago). Mientras tanto puedes usar DetoxM con datos de ejemplo y tus sesiones de desconexión."
        }
        #else
        return "Tiempo de uso no está disponible en este dispositivo."
        #endif
    }
}
