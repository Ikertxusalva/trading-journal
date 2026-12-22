import Foundation

// MARK: - Textos de «Tus datos a prueba de fallos»
//
// Todos los textos de los avisos sobre tus datos y la sincronización están aquí,
// en un solo sitio, para poder cambiarlos sin tocar la lógica.
// La app nunca dice «nube»: dice «tu cuenta». Las copias diarias están en
// Archivos → En mi iPhone → Life OS → Copias; en Ajustes la sección es «Copia de seguridad».
//
// Los textos sin marca son los aprobados por el fundador (redactados por dev-ux).
// Los marcados `// TEXTO PROVISIONAL` no tienen todavía texto aprobado.

enum DataTexts {
    // MARK: Fechas y recuentos

    private static let shortMonths = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sept", "oct", "nov", "dic"]
    private static let longMonths = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto",
                                     "septiembre", "octubre", "noviembre", "diciembre"]

    private static func parts(_ date: Date) -> (day: Int, month: Int, time: String) {
        let c = Calendar.app.dateComponents([.day, .month, .hour, .minute], from: date)
        return (c.day ?? 1, (c.month ?? 1) - 1, String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0))
    }

    /// «20 dic»
    static func shortDay(_ date: Date) -> String {
        let p = parts(date)
        return "\(p.day) \(shortMonths[p.month])"
    }

    /// «20 dic 21:14»
    static func shortDayTime(_ date: Date) -> String { "\(shortDay(date)) \(parts(date).time)" }

    /// «20 dic a las 21:14»
    static func shortDayAtTime(_ date: Date) -> String { "\(shortDay(date)) a las \(parts(date).time)" }

    /// «20 de diciembre a las 21:14» (VoiceOver)
    static func longDayAtTime(_ date: Date) -> String {
        let p = parts(date)
        return "\(p.day) de \(longMonths[p.month]) a las \(p.time)"
    }

    /// «hace 2 horas»
    static func relative(_ date: Date, now: Date = Date()) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "es_ES")
        f.unitsStyle = .full
        return f.localizedString(for: date, relativeTo: now)
    }

    private static func count(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n == 1 ? one : many)" }

    /// Lo que tiene una copia: «34 eventos, 6 hábitos, 52 entrenos» (o «… y 52 entrenos» para VoiceOver).
    static func contents(events: Int, habits: Int, sessions: Int, spoken: Bool = false) -> String {
        let items = [count(events, "evento", "eventos"), count(habits, "hábito", "hábitos"), count(sessions, "entreno", "entrenos")]
        return spoken ? items.dropLast().joined(separator: ", ") + " y " + items.last! : items.joined(separator: ", ")
    }

    // MARK: Aviso 1 · No se pudieron abrir tus datos

    static let recoveryTitle = "No se pudieron abrir tus datos"
    static let recoveryBodySignedIn = "El archivo con tus datos de este iPhone está dañado. Life OS lo ha guardado aparte, "
        + "sin borrarlo, y no ha cambiado nada en tu cuenta. Elige cómo quieres seguir."
    static let recoveryBody = "El archivo con tus datos de este iPhone está dañado. Life OS lo ha guardado aparte, "
        + "sin borrarlo. Elige cómo quieres seguir."
    static let recoveryNoCopies = "No hay copias en este iPhone. Si tienes una en iCloud Drive o en Archivos, ábrela. "
        + "Si no, empieza de cero."
    static let recoveryMostRecent = "MÁS RECIENTE"
    static let recoveryMostRecentSpoken = "La más reciente."

    static let recoveryRestoreLatest = "Restaurar la última copia"
    static func recoveryBackupDetail(date: Date, events: Int, habits: Int, sessions: Int) -> String {
        "Copia del \(shortDayAtTime(date)) · \(contents(events: events, habits: habits, sessions: sessions)). "
            + "Se pierde lo que cambiaste después."
    }
    static func recoveryBackupSpoken(date: Date, events: Int, habits: Int, sessions: Int, mostRecent: Bool) -> String {
        "\(recoveryRestoreLatest), del \(longDayAtTime(date)). "
            + "\(contents(events: events, habits: habits, sessions: sessions, spoken: true))."
            + (mostRecent ? " \(recoveryMostRecentSpoken)" : "")
    }

    static let recoveryFromAccount = "Descargar desde tu cuenta"
    static func recoveryAccountDetail(lastSync: Date, now: Date = Date()) -> String {
        "Sincronizado por última vez \(relative(lastSync, now: now))"
    }

    static let recoveryOtherCopy = "Elegir otra copia…"
    static let recoveryPickFile = "Buscar en Archivos…"
    static let recoveryPickFilePrimary = "Buscar una copia en Archivos…"
    static let recoveryStartFresh = "Empezar de cero"
    static let cancel = "Cancelar"

    static let recoveryRestoring = "Restaurando…"
    static let recoveryDownloading = "Descargando…"
    static let recoveryCopyFailed = "Esa copia tampoco se puede abrir. Prueba con otra o descarga desde tu cuenta."
    static let recoveryOffline = "No hay conexión. Comprueba el wifi o los datos móviles y vuelve a intentarlo."
    static let recoveryRetryDownload = "Reintentar"
    static func recoveryRestored(_ date: Date) -> String { "Copia del \(shortDay(date)) restaurada" }
    static let recoveryDownloaded = "Datos descargados de tu cuenta"

    static let recoveryStartFreshConfirmTitle = "¿Empezar de cero?"
    static let recoveryStartFreshConfirmMessage = "Life OS se abrirá vacío. Tus copias no se borran y el archivo dañado "
        + "se queda en Archivos → En mi iPhone → Life OS → Copias."
    static let recoveryStartFreshConfirmSignedIn = "La sincronización se desactiva en este iPhone para no vaciar tu cuenta."

    /// Diagnóstico, fila «Datos guardados».
    static func incidentStatus(_ incident: DataIncident) -> String {
        var text = "No se pudieron abrir el \(shortDayTime(incident.date)) · guardados aparte en Copias como \(incident.setAsideName)"
        switch incident.resolution {
        case .restored(let backupDate): text += " · restaurada la copia del \(shortDayTime(backupDate))"
        case .downloaded: text += " · descargados de tu cuenta"
        case .startedFresh: text += " · empezado de cero"
        case nil: break
        }
        return text
    }

    // TEXTO PROVISIONAL
    static let recoveryLockedMessage = "Life OS no ha podido leer tus datos ahora mismo. Siguen en su sitio y no se va a escribir "
        + "nada encima. Desbloquea el iPhone y vuelve a intentarlo."
    // TEXTO PROVISIONAL
    static let recoveryRetry = "Volver a intentarlo"
    // TEXTO PROVISIONAL
    static let recoveryNoAccount = "No hay ninguna sesión iniciada."
    // TEXTO PROVISIONAL
    static let recoveryAccountEmpty = "Tu cuenta no tiene datos guardados."

    // MARK: Aviso 2 · Sincronización en pausa

    static let pauseCardLabel = "SINCRONIZACIÓN EN PAUSA"
    static let pauseCardTitle = "Actualiza Life OS"
    static let pauseCardBody = "Tu cuenta tiene datos de una versión más nueva de Life OS, seguramente de otro dispositivo. "
        + "Para que no se pierda nada, este iPhone no sincronizará hasta que actualices. "
        + "Puedes seguir usando la app: lo que hagas se guarda en este iPhone."
    static let pauseCardSpoken = "Sincronización en pausa. Actualiza Life OS: tu cuenta tiene datos de una versión más nueva."
    static let pauseHowTo = "Cómo actualizar"
    static let pauseNotNow = "Ahora no"
    static let pauseSettingsStatus = "En pausa: actualiza Life OS para sincronizar"
    static let pauseAlertTitle = "Actualiza Life OS para sincronizar"
    static let pauseAlertMessage = "Tu cuenta tiene datos de una versión más nueva. Este iPhone no los toca hasta que actualices."
    static let howToTitle = "Cómo actualizar"
    static let howToMessage = "Instala la última versión de Life OS encima de esta, igual que la instalaste la primera vez. "
        + "Tus datos se conservan."
    static let ok = "Vale"
    static let syncResumed = "Sincronización reanudada"
    // TEXTO PROVISIONAL
    static let backupFromNewerVersion = "Esta copia es de una versión más nueva de Life OS. Actualiza la app para restaurarla."

    /// Diagnóstico, fila «Sincronización».
    static func pauseStatus(_ pause: SyncPause, localApp: String) -> String {
        let since = "En pausa desde el \(shortDayTime(pause.since)): tu cuenta tiene datos de "
        return since + (pause.remoteApp.map { "Life OS \($0) (aquí \(localApp))" } ?? "una versión más nueva")
    }

    // MARK: Aviso 4 · Cambios aquí y en tu cuenta (conflicto)
    // Textos aprobados por el fundador. Los marcados `// TEXTO PROVISIONAL` son casos
    // que el texto aprobado no cubre (sin fecha, sin dispositivo, error que no es de conexión…).

    /// «hoy a las 10:42», «ayer a las 22:10», «el 18 dic a las 9:30» (la hora, sin cero delante).
    static func dayAtTime(_ date: Date, now: Date = Date()) -> String {
        let cal = Calendar.app
        let c = cal.dateComponents([.hour, .minute], from: date)
        let time = "\(c.hour ?? 0):" + String(format: "%02d", c.minute ?? 0)
        if cal.isDate(date, inSameDayAs: now) { return "hoy a las \(time)" }
        if let yesterday = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(date, inSameDayAs: yesterday) {
            return "ayer a las \(time)"
        }
        return "el \(shortDay(date)) a las \(time)"
    }

    /// Recuentos de una versión: (número, palabra), para poner en negrita los que difieren.
    static func contentItems(events: Int, habits: Int, sessions: Int) -> [(Int, String)] {
        [(events, events == 1 ? "evento" : "eventos"), (habits, habits == 1 ? "hábito" : "hábitos"),
         (sessions, sessions == 1 ? "entreno" : "entrenos")]
    }

    static let conflictCardLabel = "SINCRONIZACIÓN EN PAUSA"
    static let conflictTitle = "Elige qué versión conservar"
    static let conflictCardBody = "Hay cambios en este iPhone y en tu cuenta. Hasta que elijas no se sincroniza nada, "
        + "pero puedes seguir usando la app con normalidad."
    static let conflictCompare = "Comparar versiones"
    static let conflictCardSpoken = "Sincronización en pausa. Elige qué versión conservar: hay cambios en este iPhone y en tu cuenta."
    static let conflictCardHint = "Toca dos veces para comparar las dos versiones."

    static let conflictSheetBody = "Has hecho cambios en este iPhone y, mientras tanto, tu cuenta ha cambiado desde otro "
        + "dispositivo. Para no mezclar ni perder nada, la sincronización está en pausa. Elige con qué versión te quedas: "
        + "la otra se guarda en Copias."
    static let conflictThisDeviceLabel = "ESTE IPHONE"
    static let conflictAccountLabel = "TU CUENTA"
    static let conflictKeepThisDevice = "Quedarme con la de este iPhone"
    static let conflictKeepAccount = "Quedarme con la de tu cuenta"
    static let conflictLater = "Decidir más tarde"
    static let conflictAccountChangedAgain = "Tu cuenta acaba de cambiar otra vez. Revisa las dos versiones antes de elegir."

    /// «Cambios desde hoy a las 10:42»
    static func conflictThisDeviceWhen(_ since: Date?, now: Date = Date()) -> String {
        guard let since else {
            // TEXTO PROVISIONAL (cambios de antes de que la app apuntara su hora)
            return "Cambios sin subir"
        }
        return "Cambios desde \(dayAtTime(since, now: now))"
    }

    /// «Guardada desde iPhone de Iker hoy a las 11:05»; si se llama igual que este:
    /// «Guardada desde otro dispositivo (iPhone de Iker) hoy a las 11:05».
    static func conflictAccountWhen(device: String?, date: Date, thisDevice: String, now: Date = Date()) -> String {
        let when = dayAtTime(date, now: now)
        guard let device, !device.isEmpty else {
            // TEXTO PROVISIONAL (la cuenta no dice desde qué dispositivo se guardó)
            return "Guardada desde otro dispositivo \(when)"
        }
        if device == thisDevice { return "Guardada desde otro dispositivo (\(device)) \(when)" }
        return "Guardada desde \(device) \(when)"
    }

    /// VoiceOver: cada versión es un solo botón.
    static func conflictSpoken(keep: String, when: String, events: Int, habits: Int, sessions: Int) -> String {
        "\(keep). \(when). \(contents(events: events, habits: habits, sessions: sessions, spoken: true))."
    }

    static let conflictConfirmThisDeviceTitle = "¿Quedarte con la de este iPhone?"
    static func conflictConfirmThisDeviceMessage(device: String?, date: Date, now: Date = Date()) -> String {
        let version = device.map { "\($0), \(dayAtTime(date, now: now))" }
            // TEXTO PROVISIONAL (la cuenta no dice desde qué dispositivo se guardó)
            ?? dayAtTime(date, now: now)
        return "Tu cuenta y tus otros dispositivos pasarán a tener los datos de este iPhone. "
            + "La versión de tu cuenta (\(version)) se guarda en Copias."
    }
    static let conflictConfirmAccountTitle = "¿Quedarte con la de tu cuenta?"
    static func conflictConfirmAccountMessage(since: Date?, now: Date = Date()) -> String {
        "Este iPhone pasará a tener los datos de tu cuenta. "
            + (since.map { "Lo que cambiaste aquí desde \(dayAtTime($0, now: now)) se guarda en Copias." }
               // TEXTO PROVISIONAL (sin la hora del primer cambio)
               ?? "Lo que cambiaste aquí se guarda en Copias.")
    }
    static let cancelChoice = "Cancelar"

    static let conflictUploading = "Guardando en tu cuenta…"
    static let conflictDownloading = "Descargando de tu cuenta…"
    static let conflictRetry = "Reintentar"
    static let conflictOffline = "No hay conexión, así que no se ha cambiado nada. Comprueba el wifi o los datos móviles "
        + "y vuelve a intentarlo."
    // TEXTO PROVISIONAL (error del servidor, no de conexión)
    static let conflictFailed = "No se ha podido completar, así que no se ha cambiado nada. Vuelve a intentarlo."
    // TEXTO PROVISIONAL (no se pudo escribir la copia en Copias)
    static let conflictCopyFailed = "No se pudo guardar la otra versión en Copias, así que no se ha cambiado nada. "
        + "Vuelve a intentarlo."
    static let conflictKeptThisDevice = "Te has quedado con la de este iPhone. La otra está en Copias."
    static let conflictKeptAccount = "Te has quedado con la de tu cuenta. La otra está en Copias."

    static let conflictSettingsStatus = "En pausa: elige qué versión conservar"
    static let conflictAlertTitle = "Tienes cambios en dos sitios"
    static let conflictAlertMessage = "Este iPhone y tu cuenta han cambiado por separado. Elige qué versión conservar: "
        + "la otra se guarda en Copias."
    static let conflictAlertLater = "Ahora no"

    /// «10:42» si es el mismo día que `reference`; si no, «20 dic 10:42».
    private static func timeOrDay(_ date: Date, reference: Date) -> String {
        Calendar.app.isDate(date, inSameDayAs: reference) ? parts(date).time : shortDayTime(date)
    }

    /// Diagnóstico, fila «Sincronización» con el conflicto pendiente:
    /// «En pausa desde el 21 dic 11:07: cambios en este iPhone (desde 10:42) y en tu cuenta (iPhone de Iker, 11:05)».
    static func conflictStatus(_ c: SyncConflict) -> String {
        let here = c.localSince.map { " (desde \(timeOrDay($0, reference: c.since)))" } ?? ""
        let there = (c.remoteDevice.map { "\($0), " } ?? "") + timeOrDay(c.remoteDate, reference: c.since)
        return "En pausa desde el \(shortDayTime(c.since)): cambios en este iPhone\(here) y en tu cuenta (\(there))"
    }

    /// Diagnóstico, después de elegir: «Sincronizado · el 21 dic 11:20 elegiste la versión de este iPhone;
    /// la otra está en Copias como LifeOS-descartada-cuenta-2026-12-21-1105.json».
    static func conflictOutcomeStatus(_ o: SyncConflictOutcome) -> String {
        let which = o.choice == .thisDevice ? "la versión de este iPhone"
            // TEXTO PROVISIONAL (variante de «tu cuenta», calcada de la aprobada)
            : "la versión de tu cuenta"
        return "Sincronizado · el \(shortDayTime(o.date)) elegiste \(which); la otra está en Copias como \(o.copyName)"
    }

    // MARK: Aviso 3 · Elementos sueltos que no se pudieron abrir

    static func droppedItems(_ n: Int) -> String {
        n == 1 ? "No se pudo abrir 1 elemento. El resto de tus datos está bien."
               : "No se pudieron abrir \(n) elementos. El resto de tus datos está bien."
    }

    /// Diagnóstico, fila «Datos guardados».
    static func dropStatus(_ report: DropReport) -> String {
        let total = report.counts.values.reduce(0, +)
        let detail = report.counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .map { fieldName($0.key, count: $0.value) }.joined(separator: ", ")
        return "Se leen bien · \(count(total, "elemento omitido", "elementos omitidos")) el \(shortDay(report.date)) (\(detail))"
            + (report.keptOriginal ? " · original guardado en Copias" : "")
    }

    /// «2 recordatorios», «1 entreno»… Los de recordatorios y entrenos salen del texto aprobado;
    // TEXTO PROVISIONAL (los nombres del resto de tipos)
    static func fieldName(_ key: String, count n: Int) -> String {
        let (one, many): (String, String) = switch key {
        case "events": ("evento", "eventos")
        case "reminders": ("recordatorio", "recordatorios")
        case "habits": ("hábito", "hábitos")
        case "routines": ("rutina", "rutinas")
        case "challenges": ("reto", "retos")
        case "templates": ("plantilla de entreno", "plantillas de entreno")
        case "sessions": ("entreno", "entrenos")
        case "bodyWeights": ("peso", "pesos")
        case "customExercises": ("ejercicio propio", "ejercicios propios")
        case "days": ("día", "días")
        case "usage": ("día de uso del móvil", "días de uso del móvil")
        case "appCategories": ("categoría de app", "categorías de apps")
        case "detoxSessions": ("desconexión", "desconexiones")
        case "weeks": ("revisión semanal", "revisiones semanales")
        case "health": ("dato de Salud", "datos de Salud")
        default: ("ajuste", "ajustes")
        }
        return count(n, one, many)
    }

    // MARK: Sincronización

    // TEXTO PROVISIONAL
    static let syncForeignRow = "Tu cuenta devolvió datos que no son tuyos. No se ha tocado nada en este iPhone."
    // TEXTO PROVISIONAL
    static let syncAccountItemsUnreadable = "Hay datos en tu cuenta que este iPhone no puede abrir. "
        + "No se ha bajado ni subido nada; prueba a actualizar Life OS."
}
