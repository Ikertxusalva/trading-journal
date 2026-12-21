import Foundation

// MARK: - Textos de «Tus datos a prueba de fallos»
//
// Todos los textos de los avisos sobre tus datos y la sincronización están aquí,
// en un solo sitio, para poder cambiarlos sin tocar la lógica.
// La app nunca dice «nube»: dice «tu cuenta». Las copias diarias están en
// Archivos → En mi iPhone → Life OS → Copias; en Ajustes la sección es «Copia de seguridad».

enum DataTexts {
    // MARK: Sincronización

    // TEXTO PROVISIONAL
    static let syncForeignRow = "Tu cuenta devolvió datos que no son tuyos. No se ha tocado nada en este iPhone."

    // TEXTO PROVISIONAL
    static let syncAccountItemsUnreadable = "Hay datos en tu cuenta que este iPhone no puede abrir. "
        + "No se ha bajado ni subido nada; prueba a actualizar Life OS."

    // MARK: Versión más nueva en tu cuenta (A5)

    // TEXTO PROVISIONAL
    static let pauseCardLabel = "SINCRONIZACIÓN EN PAUSA"
    // TEXTO PROVISIONAL
    static let pauseCardTitle = "Actualiza Life OS"
    // TEXTO PROVISIONAL
    static func updateMessage(remoteApp: String?, localApp: String) -> String {
        let remote = remoteApp.map { "Tu cuenta tiene datos de Life OS \($0) (aquí \(localApp))." }
            ?? "Tu cuenta tiene datos de una versión más nueva de Life OS (aquí \(localApp))."
        return remote + " Hasta que actualices no se toca tu cuenta; lo que hagas se guarda en este iPhone."
    }
    // TEXTO PROVISIONAL
    static let pauseHowTo = "Cómo actualizar"
    // TEXTO PROVISIONAL
    static let pauseNotNow = "Ahora no"
    // TEXTO PROVISIONAL
    static let pauseHowToMessage = "Instala la última versión de Life OS en este iPhone, igual que la instalaste "
        + "(la .ipa más reciente con Sideloadly o AltStore). Tus datos se quedan en el iPhone y la sincronización "
        + "se reanuda sola al abrir la app actualizada."
    // TEXTO PROVISIONAL
    static let pauseSettingsStatus = "En pausa: actualiza Life OS para sincronizar"
    // TEXTO PROVISIONAL
    static let pauseAlertTitle = "Actualiza Life OS"
    // TEXTO PROVISIONAL
    static let ok = "Vale"

    // MARK: Elementos sueltos ilegibles (A4)

    // TEXTO PROVISIONAL
    static func droppedItems(_ n: Int) -> String {
        n == 1 ? "No se pudo abrir 1 elemento. El resto de tus datos está bien."
               : "No se pudieron abrir \(n) elementos. El resto de tus datos está bien."
    }

    /// Nombre legible de cada lista (para Diagnóstico).
    // TEXTO PROVISIONAL
    static func fieldName(_ key: String) -> String {
        switch key {
        case "events": "eventos"
        case "reminders": "recordatorios"
        case "habits": "hábitos"
        case "routines": "rutinas"
        case "challenges": "retos"
        case "templates": "plantillas de entreno"
        case "sessions": "entrenos"
        case "bodyWeights": "pesos"
        case "customExercises": "ejercicios propios"
        case "days": "días"
        case "usage": "uso del móvil"
        case "appCategories": "categorías de apps"
        case "detoxSessions": "desconexiones"
        case "weeks": "revisiones semanales"
        default: key
        }
    }

    // MARK: Archivo dañado (A4)

    // TEXTO PROVISIONAL
    static let recoveryTitle = "No se pudieron leer tus datos"
    // TEXTO PROVISIONAL
    static func recoveryMessage(setAsideName: String) -> String {
        "El archivo de tus datos está dañado. Lo hemos guardado aparte, sin borrarlo, como «\(setAsideName)» en "
            + "Archivos → En mi iPhone → Life OS → Copias. Mientras eliges qué hacer no se sube nada a tu cuenta."
    }
    // TEXTO PROVISIONAL
    static let recoveryLockedMessage = "Life OS no ha podido leer tus datos ahora mismo. Siguen en su sitio y no se va a escribir "
        + "nada encima. Desbloquea el iPhone y vuelve a intentarlo."
    // TEXTO PROVISIONAL
    static let recoveryRetry = "Volver a intentarlo"
    // TEXTO PROVISIONAL
    static func recoveryRestoreLatest(_ day: String) -> String { "Restaurar la copia del \(day)" }
    // TEXTO PROVISIONAL
    static let recoveryFromAccount = "Descargar desde tu cuenta"
    // TEXTO PROVISIONAL
    static let recoveryPickFile = "Buscar en Archivos…"
    // TEXTO PROVISIONAL
    static let recoveryStartFresh = "Empezar de cero"
    // TEXTO PROVISIONAL
    static let recoveryStartFreshConfirmTitle = "¿Empezar de cero?"
    // TEXTO PROVISIONAL
    static let recoveryStartFreshConfirmMessage = "Life OS se abrirá sin datos. El archivo dañado sigue en Copias."
    // TEXTO PROVISIONAL
    static let recoveryStartFreshConfirmMessageSignedIn = "Life OS se abrirá sin datos. El archivo dañado sigue en Copias. "
        + "Para no vaciar tu cuenta, la sincronización se desactiva en este iPhone (puedes volver a activarla en Ajustes → Cuenta)."
    // TEXTO PROVISIONAL
    static let recoveryPickFileInvalid = "Ese archivo no es una copia de Life OS que se pueda abrir."
    // TEXTO PROVISIONAL
    static let recoveryNoAccount = "No hay ninguna sesión iniciada."
    // TEXTO PROVISIONAL
    static let recoveryAccountEmpty = "Tu cuenta no tiene datos guardados."
    // TEXTO PROVISIONAL
    static let recoveryOffline = "Sin conexión. Inténtalo de nuevo."
}
