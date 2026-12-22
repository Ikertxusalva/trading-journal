import Foundation
import UIKit

// MARK: - Sincronización con tu cuenta
//
// Ver SyncService para el formato. Aquí: cuándo se sincroniza y qué se hace
// con el resultado. Lo que sabe cada dispositivo (última versión de la nube
// conocida, si hay cambios sin subir…) se guarda en UserDefaults: no forma
// parte de tus datos.

struct SyncState: Equatable {
    var running = false
    var lastSync: Date?
    var error: String?
    /// En pausa porque tu cuenta tiene datos de una versión más nueva de Life OS.
    var paused: SyncPause?
    /// En pausa porque cambiaste cosas aquí y tu cuenta cambió desde otro dispositivo:
    /// falta que elijas qué versión conservar.
    var conflict: SyncConflict?
}

/// Conflicto real: hay cambios tuyos sin subir y tu cuenta cambió desde la última
/// sincronización (con otro contenido). No se sube ni se baja nada hasta que eliges.
struct SyncConflict: Equatable {
    /// Versión de tu cuenta con la que se compara (su marca).
    var remoteStamp: String
    /// Dispositivo que la subió y cuándo.
    var remoteDevice: String?
    var remoteDate: Date
    /// Primer cambio sin subir de este iPhone (nil si es de antes de apuntarlo).
    var localSince: Date?
    /// Desde cuándo está en pausa.
    var since = Date()
}

/// Qué versión conservar en un conflicto.
enum SyncConflictChoice: String, Equatable { case thisDevice, account }

/// Resultado de elegir: se aplica entera o no se aplica.
enum SyncConflictResult: Equatable {
    case done
    /// Tu cuenta volvió a cambiar: la pregunta enseña la versión nueva y no se aplicó nada.
    case accountChanged
    /// No se aplicó nada (sin conexión, error del servidor o sin poder escribir en Copias).
    case failed(String)
}

/// Lo que elegiste en el último conflicto (para Diagnóstico).
struct SyncConflictOutcome: Equatable {
    var date: Date
    var choice: SyncConflictChoice
    /// Nombre en Copias de la versión que no elegiste.
    var copyName: String
}

/// Lo que se muestra de cada versión en la pregunta.
struct SyncVersionSummary: Equatable {
    var date: Date?
    var device: String?
    var events: Int
    var habits: Int
    var sessions: Int
}

/// Tu cuenta tiene datos de un formato más nuevo que el que entiende esta app:
/// no se toca la cuenta hasta que actualices. Lo que hagas se sigue guardando aquí.
struct SyncPause: Equatable {
    var remoteFormat: Int
    /// Versión de Life OS que subió esos datos (si la apuntó).
    var remoteApp: String?
    /// Desde cuándo está en pausa.
    var since = Date()

    /// Misma causa (aunque se detectara en otro momento).
    func sameCause(as other: SyncPause?) -> Bool {
        remoteFormat == other?.remoteFormat && remoteApp == other?.remoteApp
    }
}

/// Lo que este dispositivo recuerda de la sincronización. En la app vive en
/// UserDefaults (mismas claves que antes, para no perder el estado al actualizar);
/// en el diagnóstico, en memoria.
final class SyncLedger {
    private let defaults: UserDefaults?
    /// Carpeta para lo que no cabe bien en UserDefaults (la versión de tu cuenta en conflicto).
    private let folder: URL?
    private var memory: [String: Any] = [:]

    init(defaults: UserDefaults?, folder: URL? = nil) {
        self.defaults = defaults
        self.folder = folder
    }
    static func inMemory() -> SyncLedger { SyncLedger(defaults: nil) }

    /// En la app: UserDefaults y Application Support/Sincronización.
    static func live() -> SyncLedger {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        return SyncLedger(defaults: .standard, folder: support?.appendingPathComponent("Sincronización", isDirectory: true))
    }

    private func get(_ key: String) -> Any? { defaults.map { $0.object(forKey: key) } ?? memory[key] }
    private func put(_ value: Any?, _ key: String) {
        if let defaults {
            if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
        } else {
            memory[key] = value
        }
    }

    var enabled: Bool {
        get { get(AppStore.SyncKey.enabled) as? Bool ?? true }
        set { put(newValue, AppStore.SyncKey.enabled) }
    }
    /// Última versión de la cuenta que conoce este dispositivo.
    var stamp: String? {
        get { get(AppStore.SyncKey.stamp) as? String }
        set { put(newValue, AppStore.SyncKey.stamp) }
    }
    /// Huella de lo último que se subió o se bajó.
    var digest: String? {
        get { get(AppStore.SyncKey.digest) as? String }
        set { put(newValue, AppStore.SyncKey.digest) }
    }
    /// Hay cambios tuyos sin subir (los automáticos de la app no cuentan).
    var dirty: Bool {
        get { get(AppStore.SyncKey.dirty) as? Bool ?? false }
        set {
            put(newValue, AppStore.SyncKey.dirty)
            if !newValue { unsyncedSince = nil }
        }
    }
    /// Cuándo hiciste el primer cambio que aún no se ha subido.
    var unsyncedSince: Date? {
        get { (get(AppStore.SyncKey.unsyncedSince) as? Double).map { Date(timeIntervalSinceReferenceDate: $0) } }
        set { put(newValue?.timeIntervalSinceReferenceDate, AppStore.SyncKey.unsyncedSince) }
    }
    /// Contador de cambios tuyos: así se sabe si cambiaste algo durante una subida o
    /// una bajada sin confundirlo con lo que cambia la app sola.
    var userEdits: Int {
        get { get(AppStore.SyncKey.userEdits) as? Int ?? 0 }
        set { put(newValue, AppStore.SyncKey.userEdits) }
    }
    /// `userEdits` cuando empezó la subida que aún no tiene respuesta.
    var editsAtPendingUpload: Int? {
        get { get(AppStore.SyncKey.editsAtPendingUpload) as? Int }
        set { put(newValue, AppStore.SyncKey.editsAtPendingUpload) }
    }

    /// Apunta un cambio tuyo.
    func noteUserEdit(at date: Date = Date()) {
        // Si ya había cambios sin subir de antes de apuntar la fecha, se deja sin fecha.
        if !dirty { unsyncedSince = date }
        dirty = true
        userEdits += 1
        localModified = date
    }
    var localModified: Date? {
        get { (get(AppStore.SyncKey.localModified) as? Double).map { Date(timeIntervalSince1970: $0) } }
        set { put(newValue?.timeIntervalSince1970, AppStore.SyncKey.localModified) }
    }
    var user: String? {
        get { get(AppStore.SyncKey.user) as? String }
        set { put(newValue, AppStore.SyncKey.user) }
    }
    var lastSync: Date? {
        get { (get(AppStore.SyncKey.lastSync) as? Double).map { Date(timeIntervalSince1970: $0) } }
        set { put(newValue?.timeIntervalSince1970, AppStore.SyncKey.lastSync) }
    }
    /// Huella de una subida empezada y aún sin respuesta (si se pierde, se reconoce después).
    var pendingUploadDigest: String? {
        get { get(AppStore.SyncKey.pendingUpload) as? String }
        set { put(newValue, AppStore.SyncKey.pendingUpload) }
    }

    var pause: SyncPause? {
        get {
            guard let format = get(AppStore.SyncKey.pausedFormat) as? Int else { return nil }
            // Con la referencia nativa de Date la ida y vuelta es exacta.
            let since = (get(AppStore.SyncKey.pausedSince) as? Double).map { Date(timeIntervalSinceReferenceDate: $0) } ?? Date()
            return SyncPause(remoteFormat: format, remoteApp: get(AppStore.SyncKey.pausedApp) as? String, since: since)
        }
        set {
            put(newValue?.remoteFormat, AppStore.SyncKey.pausedFormat)
            put(newValue?.remoteApp, AppStore.SyncKey.pausedApp)
            put(newValue?.since.timeIntervalSinceReferenceDate, AppStore.SyncKey.pausedSince)
        }
    }
    /// Conflicto pendiente de elegir (sobrevive a cerrar la app).
    var conflict: SyncConflict? {
        get {
            guard let stamp = get(AppStore.SyncKey.conflictStamp) as? String else { return nil }
            func date(_ key: String) -> Date? { (get(key) as? Double).map { Date(timeIntervalSinceReferenceDate: $0) } }
            return SyncConflict(remoteStamp: stamp, remoteDevice: get(AppStore.SyncKey.conflictDevice) as? String,
                                remoteDate: date(AppStore.SyncKey.conflictDate) ?? Date(),
                                localSince: date(AppStore.SyncKey.conflictLocalSince),
                                since: date(AppStore.SyncKey.conflictSince) ?? Date())
        }
        set {
            put(newValue?.remoteStamp, AppStore.SyncKey.conflictStamp)
            put(newValue?.remoteDevice, AppStore.SyncKey.conflictDevice)
            put(newValue?.remoteDate.timeIntervalSinceReferenceDate, AppStore.SyncKey.conflictDate)
            put(newValue?.localSince?.timeIntervalSinceReferenceDate, AppStore.SyncKey.conflictLocalSince)
            put(newValue?.since.timeIntervalSinceReferenceDate, AppStore.SyncKey.conflictSince)
            if newValue == nil { conflictPayload = nil }
        }
    }
    /// La versión de tu cuenta en conflicto, tal cual (para enseñarla y, si la eliges, aplicarla).
    var conflictPayload: Data? {
        get {
            guard let folder else { return memory[AppStore.SyncKey.conflictPayload] as? Data }
            return try? Data(contentsOf: folder.appendingPathComponent(AppStore.SyncKey.conflictPayload))
        }
        set {
            guard let folder else { memory[AppStore.SyncKey.conflictPayload] = newValue; return }
            let url = folder.appendingPathComponent(AppStore.SyncKey.conflictPayload)
            if let newValue {
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try? newValue.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            } else {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    /// Lo que elegiste en el último conflicto.
    var conflictOutcome: SyncConflictOutcome? {
        get {
            guard let raw = get(AppStore.SyncKey.outcomeChoice) as? String, let choice = SyncConflictChoice(rawValue: raw),
                  let date = get(AppStore.SyncKey.outcomeDate) as? Double,
                  let name = get(AppStore.SyncKey.outcomeCopy) as? String else { return nil }
            return SyncConflictOutcome(date: Date(timeIntervalSinceReferenceDate: date), choice: choice, copyName: name)
        }
        set {
            put(newValue?.choice.rawValue, AppStore.SyncKey.outcomeChoice)
            put(newValue?.date.timeIntervalSinceReferenceDate, AppStore.SyncKey.outcomeDate)
            put(newValue?.copyName, AppStore.SyncKey.outcomeCopy)
        }
    }

    /// «Ahora no» en la tarjeta de Inicio la oculta hasta esta fecha.
    var pauseCardHiddenUntil: Date? {
        get { (get(AppStore.SyncKey.pauseCardHiddenUntil) as? Double).map { Date(timeIntervalSince1970: $0) } }
        set { put(newValue?.timeIntervalSince1970, AppStore.SyncKey.pauseCardHiddenUntil) }
    }

    /// Olvida la cuenta (cerrar sesión, cambiar de cuenta…).
    func forgetAccount() {
        stamp = nil; digest = nil; user = nil; lastSync = nil; pause = nil; pauseCardHiddenUntil = nil; conflict = nil
        conflictOutcome = nil
    }
}

/// Con qué sincroniza el almacén. `nil` en memoria salvo que el diagnóstico ponga uno.
@MainActor
struct SyncEnvironment {
    var transport: SyncTransport
    var ledger: SyncLedger
    var isSignedIn: @MainActor () -> Bool
    /// Cuenta con el token al día (renueva si hace falta).
    var account: @MainActor () async -> AuthService.Account?
    var device: String
    /// Versión de esta app (se guarda junto con lo que se sube).
    var appVersion: String
    /// Subir solo a los pocos segundos de cada cambio (en el diagnóstico, no).
    var autoSync: Bool
    /// Espera tras un cambio antes de subirlo.
    var autoSyncDelay: TimeInterval = 4
    /// Primera espera antes de reintentar tras un error (se dobla en cada intento).
    var retryBase: TimeInterval = 30
    /// Pide a iOS unos segundos más si la app pasa a segundo plano a mitad (devuelve cómo terminar).
    var beginBackgroundWork: (@MainActor () -> (@MainActor () -> Void))? = nil

    static func live() -> SyncEnvironment {
        SyncEnvironment(
            transport: SupabaseSyncTransport(),
            ledger: .live(),
            isSignedIn: { AuthService.shared.isSignedIn },
            account: {
                await AuthService.shared.refreshIfNeeded()
                return AuthService.shared.account
            },
            device: UIDevice.current.name,
            appVersion: AppStore.appVersion,
            autoSync: true,
            beginBackgroundWork: {
                var id = UIBackgroundTaskIdentifier.invalid
                id = UIApplication.shared.beginBackgroundTask(withName: "Sincronizar con tu cuenta") {
                    UIApplication.shared.endBackgroundTask(id)
                    id = .invalid
                }
                return {
                    guard id != .invalid else { return }
                    UIApplication.shared.endBackgroundTask(id)
                    id = .invalid
                }
            })
    }
}

extension AppStore {
    enum SyncKey {
        static let enabled = "sync.enabled"
        static let stamp = "sync.stamp"
        static let digest = "sync.digest"
        static let dirty = "sync.dirty"
        static let localModified = "sync.localModified"
        static let user = "sync.user"
        static let lastSync = "sync.lastSync"
        static let pausedFormat = "sync.pausedFormat"
        static let pausedApp = "sync.pausedApp"
        static let pausedSince = "sync.pausedSince"
        static let pendingUpload = "sync.pendingUploadDigest"
        static let pauseCardHiddenUntil = "sync.pauseCardHiddenUntil"
        static let unsyncedSince = "sync.unsyncedSince"
        static let userEdits = "sync.userEdits"
        static let editsAtPendingUpload = "sync.editsAtPendingUpload"
        static let conflictStamp = "sync.conflictStamp"
        static let conflictDevice = "sync.conflictDevice"
        static let conflictDate = "sync.conflictDate"
        static let conflictLocalSince = "sync.conflictLocalSince"
        static let conflictSince = "sync.conflictSince"
        static let conflictPayload = "cuenta-en-conflicto.json"
        static let outcomeChoice = "sync.conflictOutcomeChoice"
        static let outcomeDate = "sync.conflictOutcomeDate"
        static let outcomeCopy = "sync.conflictOutcomeCopy"
    }

    /// Versión de Life OS (CFBundleShortVersionString).
    static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }


    var syncEnabled: Bool {
        get { syncEnvironment?.ledger.enabled ?? false }
        set {
            syncEnvironment?.ledger.enabled = newValue
            objectWillChange.send()
            if newValue { Task { await syncNow() } }
        }
    }

    /// Solo con tus datos reales (o el entorno del diagnóstico), con sesión iniciada
    /// y la sincronización activada.
    var canSync: Bool {
        guard let env = syncEnvironment, dataIsSafeToShare else { return false }
        return env.ledger.enabled && env.isSignedIn()
    }

    var lastSyncDate: Date? {
        syncState.lastSync ?? syncEnvironment?.ledger.lastSync
    }

    /// Llamado en cada cambio de `data`: lo apunta y sube a los pocos segundos.
    /// Lo que cambia la app sola (`automaticChange`) no cuenta como cambio tuyo.
    func noteLocalChangeForSync() {
        guard !applyingRemote, automaticChangeDepth == 0, let env = syncEnvironment else { return }
        env.ledger.noteUserEdit()
        guard canSync, env.autoSync else { return }
        scheduleSync(after: env.autoSyncDelay)
    }

    /// Cambios que hace la app sin que actúes (pasar «Mañana» a «Hoy», apuntar que un
    /// entreno ya está en Salud, enlazar con el Calendario…). Se guardan, pero no cuentan
    /// como cambios tuyos: por sí solos no se suben ni pisan tu cuenta. Si tu cuenta
    /// cambió, se baja y se vuelven a aplicar encima (`keepingAutomaticState`).
    func automaticChange(_ body: () -> Void) {
        automaticChangeDepth += 1
        defer { automaticChangeDepth -= 1 }
        body()
    }

    /// Si un cambio toca lo que se sincroniza (no solo Salud o Tiempo de uso).
    nonisolated static func changesSyncedData(from old: AppData, to new: AppData) -> Bool {
        let deviceChanged = old.health != new.health || old.usage != new.usage
            || old.healthLinked != new.healthLinked || old.screenTimeLinked != new.screenTimeLinked
        guard deviceChanged else { return true }
        var o = old
        o.health = new.health
        o.usage = new.usage
        o.healthLinked = new.healthLinked
        o.screenTimeLinked = new.screenTimeLinked
        return o != new
    }

    /// Datos bajados de tu cuenta con lo que este dispositivo había apuntado por su cuenta:
    /// entrenos ya guardados en Salud y enlaces con el Calendario y Recordatorios del iPhone.
    /// (Sin esto se volverían a guardar en Salud o a exportar al Calendario.)
    nonisolated static func keepingAutomaticState(of local: AppData, in remote: AppData) -> AppData {
        var out = remote
        let saved = Set(local.sessions.filter { $0.savedToHealth == true }.map(\.id))
        for i in out.sessions.indices where saved.contains(out.sessions[i].id) { out.sessions[i].savedToHealth = true }
        let eventKeys = Dictionary(local.events.compactMap { e in e.externalKey.map { (e.id, $0) } }, uniquingKeysWith: { a, _ in a })
        for i in out.events.indices where out.events[i].externalKey == nil {
            out.events[i].externalKey = eventKeys[out.events[i].id]
        }
        let reminderKeys = Dictionary(local.reminders.compactMap { r in r.externalKey.map { (r.id, $0) } }, uniquingKeysWith: { a, _ in a })
        for i in out.reminders.indices where out.reminders[i].externalKey == nil {
            out.reminders[i].externalKey = reminderKeys[out.reminders[i].id]
        }
        return out
    }

    /// Programa una sincronización. Si ya hay una en marcha no se cancela (se perdería
    /// la subida a medias y saldría «Sin conexión»): se apunta otra pasada al terminar.
    func scheduleSync(after delay: TimeInterval) {
        guard !syncState.running else {
            syncAgain = true
            return
        }
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await self?.syncNow()
        }
    }

    /// Espera antes del reintento número `attempt` (1, 2…): base, doble… hasta 15 min.
    static func retryDelay(attempt: Int, base: TimeInterval) -> TimeInterval {
        min(base * pow(2, Double(max(0, attempt - 1))), 15 * 60)
    }

    /// Al cerrar sesión: este dispositivo olvida la cuenta (tus datos se quedan aquí).
    func resetSync() {
        syncEnvironment?.ledger.forgetAccount()
        syncState = SyncState()
    }

    /// Al abrir: recupera la pausa por versión y el conflicto que quedaron apuntados.
    func restoreSyncPause() {
        syncState.paused = syncEnvironment?.ledger.pause
        syncState.conflict = syncEnvironment?.ledger.conflict
    }

    /// Compara con la cuenta y sube o baja lo que toque.
    ///
    /// Si ya hay una sincronización en marcha no se descarta la petición: se apunta
    /// y se hace otra pasada al terminar. También se repite si tus datos cambiaron
    /// mientras se subían o bajaban (hasta `maxSyncPasses` seguidas; si sigues
    /// editando, el siguiente cambio vuelve a programarla).
    func syncNow() async {
        guard let env = syncEnvironment, canSync else { return }
        guard !syncState.running else {
            syncAgain = true
            return
        }
        syncState.running = true
        let endBackgroundWork = env.beginBackgroundWork?()
        var passes = 0
        var failed = false
        repeat {
            syncAgain = false
            passes += 1
            if !(await syncPass(env)) {
                failed = true
                break
            }
        } while syncAgain && passes < Self.maxSyncPasses && canSync
        syncState.running = false
        endBackgroundWork?()
        // Lo pedido durante la última pasada queda pendiente y se programa.
        let pending = syncAgain
        syncAgain = false
        guard env.autoSync, canSync else { return }
        if failed {
            // Error (sin conexión, servidor…): se reintenta con espera creciente.
            // En pausa por versión no se reintenta: se vuelve a mirar con el siguiente cambio.
            guard syncState.error != nil else { return }
            syncRetryAttempt += 1
            scheduleSync(after: Self.retryDelay(attempt: syncRetryAttempt, base: env.retryBase))
        } else {
            syncRetryAttempt = 0
            if pending || env.ledger.dirty { scheduleSync(after: env.autoSyncDelay) }
        }
    }

    static let maxSyncPasses = 4

    /// Una pasada: lee la cuenta, decide y sube o baja. Devuelve false si falló.
    private func syncPass(_ env: SyncEnvironment) async -> Bool {
        let ledger = env.ledger
        guard let account = await env.account() else { return false }
        do {
            if ledger.user != account.userID {
                // Otra cuenta (o la primera vez): se empieza de cero.
                ledger.stamp = nil
                ledger.digest = nil
                ledger.user = account.userID
            }
            // Foto de lo que hay ahora. Todo lo que se decida y suba es esta foto;
            // lo que cambie mientras tanto se detecta al final comparando huellas.
            guard let payload = SyncService.payload(data, appVersion: env.appVersion) else {
                throw SyncService.SyncError.invalidResponse
            }
            let digest = SyncService.digest(payload)
            // Cambios tuyos hasta esta foto: si hay más al terminar, quedan pendientes.
            let editsAtStart = ledger.userEdits
            var dirty = ledger.dirty
            // Solo cambió algo propio del dispositivo (Salud…): no hay nada que subir.
            if dirty && digest == ledger.digest {
                dirty = false
                ledger.dirty = false
            }
            let remote = try await env.transport.fetch(userID: account.userID, token: account.accessToken)
            // A5 · Datos de una versión más nueva: no se bajan (no se entenderían del todo)
            // ni se sube nada encima. Lo de aquí se sigue guardando y queda pendiente.
            if let remote {
                let info = SyncService.formatInfo(of: remote.payload)
                if info.format > AppData.currentFormatVersion {
                    setSyncPause(SyncPause(remoteFormat: info.format, remoteApp: info.app), env)
                    syncState.error = nil
                    return false
                }
            }
            setSyncPause(nil, env)
            // I2 · Tu cuenta cambió, pero su contenido es lo que subió este iPhone (se perdió la
            // respuesta o la app pasó a segundo plano a mitad) o ya es igual que lo de aquí:
            // no es un conflicto, se adopta su marca.
            if let remote, remote.stamp != ledger.stamp {
                let remoteDigest = SyncService.digest(remote.payload)
                if remoteDigest == digest {
                    ledger.stamp = remote.stamp
                    ledger.digest = remoteDigest
                    dirty = false
                    ledger.dirty = false
                } else if remoteDigest == ledger.pendingUploadDigest {
                    ledger.stamp = remote.stamp
                    ledger.digest = remoteDigest
                    // Pendiente solo si cambiaste algo después de empezar esa subida.
                    dirty = ledger.editsAtPendingUpload.map { ledger.userEdits != $0 } ?? true
                    ledger.dirty = dirty
                }
            }
            ledger.pendingUploadDigest = nil
            ledger.editsAtPendingUpload = nil
            let merged = remote.flatMap { SyncService.mergedReporting(remote: $0.payload, keepingDeviceFieldsOf: data) }
            if let merged, merged.dropped > 0 {
                // Algo de tu cuenta no se puede leer aquí: ni se baja (se perdería) ni se pisa.
                syncState.error = DataTexts.syncAccountItemsUnreadable
                return false
            }
            // Conflicto real: cambios tuyos sin subir y tu cuenta cambió desde la última
            // sincronización con otro contenido. Ni se sube ni se baja: se pregunta.
            if dirty, let remote, ledger.stamp != nil, remote.stamp != ledger.stamp {
                if SyncService.digest(remote.payload) == ledger.digest {
                    // Solo cambió la marca (mismo contenido que se conocía): no es un conflicto.
                    ledger.stamp = remote.stamp
                } else {
                    setSyncConflict(remote, env)
                    syncState.error = nil
                    return false
                }
            }
            setSyncConflict(nil, env)
            let remoteData = merged?.data
            let decision = SyncService.decide(
                remoteStamp: remote?.stamp, knownStamp: ledger.stamp, dirty: dirty,
                localItems: Backup.itemCount(data), remoteItems: remoteData.map(Backup.itemCount) ?? 0)

            switch decision {
            case .upload:
                if let remote, (ledger.stamp != nil && remote.stamp != ledger.stamp) || keepAccountCopyOnNextUpload {
                    // Tu cuenta cambió desde otro dispositivo y aquí hay cambios sin subir (ganan
                    // los de aquí), o se va a subir una copia restaurada: antes, la versión de
                    // tu cuenta se guarda en Copias.
                    keepReplacedAccountCopy(remote.payload)
                }
                ledger.pendingUploadDigest = digest
                ledger.editsAtPendingUpload = editsAtStart
                let stamp = try await env.transport.upload(payload, userID: account.userID,
                                                           device: env.device, token: account.accessToken)
                ledger.pendingUploadDigest = nil
                ledger.editsAtPendingUpload = nil
                ledger.stamp = stamp
                ledger.digest = digest
                keepAccountCopyOnNextUpload = false
                // Solo cuenta como subido si no cambiaste nada durante la subida (lo que
                // cambie la app sola mientras tanto no hace falta subirlo).
                if ledger.userEdits == editsAtStart {
                    ledger.dirty = false
                } else {
                    ledger.dirty = true
                    syncAgain = true
                }
            case .download:
                guard let remote, remoteData != nil else { throw SyncService.SyncError.invalidResponse }
                // Nunca se baja encima de cambios tuyos hechos mientras se leía la cuenta:
                // se repite la pasada y esos cambios cuentan como pendientes.
                guard ledger.userEdits == editsAtStart else {
                    ledger.dirty = true
                    syncAgain = true
                    break
                }
                // Salud y Tiempo de uso, tal como están ahora (pueden haber cambiado mientras tanto).
                guard let fresh = SyncService.merged(remote: remote.payload, keepingDeviceFieldsOf: data) else {
                    throw SyncService.SyncError.invalidResponse
                }
                // Lo que la app había apuntado o cambiado sola se vuelve a aplicar encima.
                applyRemote(Self.keepingAutomaticState(of: data, in: fresh))
                rollOverReminders()
                ledger.stamp = remote.stamp
                ledger.digest = SyncService.digest(remote.payload)
                ledger.dirty = false
            case .nothing:
                if let remote { ledger.stamp = remote.stamp }
            }
            let now = Date()
            ledger.lastSync = now
            syncState.lastSync = now
            syncState.error = nil
            return true
        } catch {
            syncState.error = (error as? LocalizedError)?.errorDescription ?? "Sin conexión. Se reintentará."
            return false
        }
    }

    /// Pone o quita la pausa por versión (y la recuerda entre aperturas).
    func setSyncPause(_ pause: SyncPause?, _ env: SyncEnvironment) {
        let current = env.ledger.pause
        if let pause {
            // Misma causa: se conserva desde cuándo está en pausa.
            let kept = pause.sameCause(as: current) ? current! : pause
            env.ledger.pause = kept
            syncState.paused = kept
        } else if current != nil || syncState.paused != nil {
            env.ledger.pause = nil
            env.ledger.pauseCardHiddenUntil = nil
            syncState.paused = nil
            show(DataTexts.syncResumed, icon: "arrow.triangle.2.circlepath")
        }
    }

    /// Apunta (o quita) el conflicto. Si tu cuenta vuelve a cambiar mientras esperas,
    /// la pregunta pasa a enseñar su versión más reciente.
    func setSyncConflict(_ remote: SyncService.Remote?, _ env: SyncEnvironment) {
        let ledger = env.ledger
        guard let remote else {
            if ledger.conflict != nil || syncState.conflict != nil {
                ledger.conflict = nil
                syncState.conflict = nil
            }
            return
        }
        let current = ledger.conflict
        if current?.remoteStamp == remote.stamp, ledger.conflictPayload != nil {
            syncState.conflict = current
            return
        }
        let conflict = SyncConflict(remoteStamp: remote.stamp, remoteDevice: remote.device, remoteDate: remote.updatedAt,
                                    localSince: ledger.unsyncedSince, since: current?.since ?? Date())
        ledger.conflictPayload = remote.payload
        ledger.conflict = conflict
        syncState.conflict = conflict
    }

    /// Las dos versiones tal como se enseñan en la pregunta.
    func syncConflictVersions() -> (thisDevice: SyncVersionSummary, account: SyncVersionSummary)? {
        guard let conflict = syncState.conflict, let payload = syncEnvironment?.ledger.conflictPayload,
              let remote = SyncService.merged(remote: payload, keepingDeviceFieldsOf: data) else { return nil }
        let here = SyncVersionSummary(date: conflict.localSince, device: nil, events: data.events.count,
                                      habits: data.habits.count, sessions: data.sessions.count)
        let there = SyncVersionSummary(date: conflict.remoteDate, device: conflict.remoteDevice, events: remote.events.count,
                                       habits: remote.habits.count, sessions: remote.sessions.count)
        return (here, there)
    }

    /// Conserva la versión elegida, entera o nada:
    /// 1. vuelve a leer tu cuenta; si cambió desde que se hizo la pregunta, la pregunta pasa a
    ///    la versión nueva y no se aplica nada (`.accountChanged`);
    /// 2. guarda la otra versión en Copias (`LifeOS-descartada-…`, con la fecha de esa versión);
    ///    si no se puede, no se aplica nada;
    /// 3. «Este iPhone» sube lo de aquí (si falla la subida, tu cuenta y la marca de este iPhone
    ///    siguen como estaban); «Tu cuenta» aplica la versión leída en el paso 1.
    func resolveSyncConflict(keeping choice: SyncConflictChoice, now: Date = Date()) async -> SyncConflictResult {
        guard let env = syncEnvironment, env.ledger.conflict != nil else { return .done }
        // No a la vez que una sincronización.
        let end = Date().addingTimeInterval(10)
        while syncState.running && Date() < end { try? await Task.sleep(nanoseconds: 20_000_000) }
        guard !syncState.running else { return .failed(DataTexts.conflictFailed) }
        syncState.running = true
        let result = await applyConflictChoice(choice, env, now: now)
        syncState.running = false
        if result == .done, syncAgain || env.ledger.dirty {
            syncAgain = false
            await syncNow()
        }
        return result
    }

    private func applyConflictChoice(_ choice: SyncConflictChoice, _ env: SyncEnvironment, now: Date) async -> SyncConflictResult {
        let ledger = env.ledger
        guard let conflict = ledger.conflict else { return .done }
        guard let dir = localBackupDirectory else { return .failed(DataTexts.conflictCopyFailed) }
        guard let account = await env.account() else { return .failed(DataTexts.conflictFailed) }
        do {
            guard let remote = try await env.transport.fetch(userID: account.userID, token: account.accessToken) else {
                return .failed(DataTexts.conflictFailed)
            }
            let info = SyncService.formatInfo(of: remote.payload)
            if info.format > AppData.currentFormatVersion {
                // Hay que actualizar antes de poder comparar.
                setSyncPause(SyncPause(remoteFormat: info.format, remoteApp: info.app), env)
                return .accountChanged
            }
            guard remote.stamp == conflict.remoteStamp else {
                setSyncConflict(remote, env)
                return .accountChanged
            }
            switch choice {
            case .thisDevice:
                guard let payload = SyncService.payload(data, appVersion: env.appVersion) else {
                    return .failed(DataTexts.conflictFailed)
                }
                let digest = SyncService.digest(payload)
                let editsAtStart = ledger.userEdits
                guard let copy = try? Backup.writeSnapshot(remote.payload, prefix: Backup.discardedAccountPrefix, in: dir,
                                                           keep: Backup.keepDiscarded, now: remote.updatedAt,
                                                           timeFormat: "HHmm") else {
                    return .failed(DataTexts.conflictCopyFailed)
                }
                // Si se pierde la respuesta, la próxima sincronización lo reconoce (I2).
                ledger.pendingUploadDigest = digest
                ledger.editsAtPendingUpload = editsAtStart
                let stamp = try await env.transport.upload(payload, userID: account.userID,
                                                           device: env.device, token: account.accessToken)
                ledger.pendingUploadDigest = nil
                ledger.editsAtPendingUpload = nil
                ledger.stamp = stamp
                ledger.digest = digest
                ledger.dirty = ledger.userEdits != editsAtStart
                keepAccountCopyOnNextUpload = false
                finishConflict(choice, copy: copy, env, now: now)
                show(DataTexts.conflictKeptThisDevice)
            case .account:
                guard let fresh = SyncService.merged(remote: remote.payload, keepingDeviceFieldsOf: data),
                      let raw = Backup.encode(data) else { return .failed(DataTexts.conflictFailed) }
                guard let copy = try? Backup.writeSnapshot(raw, prefix: Backup.discardedDevicePrefix, in: dir,
                                                           keep: Backup.keepDiscarded, now: ledger.localModified ?? now,
                                                           timeFormat: "HHmm") else {
                    return .failed(DataTexts.conflictCopyFailed)
                }
                applyRemote(Self.keepingAutomaticState(of: data, in: fresh), keepLocalCopy: false, notice: nil)
                rollOverReminders()
                ledger.stamp = remote.stamp
                ledger.digest = SyncService.digest(remote.payload)
                ledger.dirty = false
                finishConflict(choice, copy: copy, env, now: now)
                show(DataTexts.conflictKeptAccount)
            }
            return .done
        } catch {
            return .failed(error is URLError ? DataTexts.conflictOffline : DataTexts.conflictFailed)
        }
    }

    private func finishConflict(_ choice: SyncConflictChoice, copy: URL, _ env: SyncEnvironment, now: Date) {
        setSyncConflict(nil, env)
        env.ledger.conflictOutcome = SyncConflictOutcome(date: now, choice: choice, copyName: copy.lastPathComponent)
        env.ledger.lastSync = now
        syncState.lastSync = now
        syncState.error = nil
    }

    /// La tarjeta «Sincronización en pausa» de Inicio (salvo si pulsaste «Ahora no» hace menos de 24 h).
    func showsSyncPauseCard(now: Date = Date()) -> Bool {
        guard syncState.paused != nil, canSync else { return false }
        return (syncEnvironment?.ledger.pauseCardHiddenUntil).map { now >= $0 } ?? true
    }

    func hideSyncPauseCard(now: Date = Date()) {
        syncEnvironment?.ledger.pauseCardHiddenUntil = now.addingTimeInterval(24 * 3600)
        objectWillChange.send()
    }

    /// Guarda en Copias (con nombre único) la versión de tu cuenta que se va a sustituir.
    private func keepReplacedAccountCopy(_ payload: Data) {
        guard let local = localBackupDirectory else { return }
        try? Backup.writeSnapshot(payload, prefix: Backup.replacedAccountPrefix, in: local)
    }

    /// Sustituye tus datos por los de tu cuenta, guardando antes los de aquí en Copias.
    func applyRemote(_ remote: AppData, keepLocalCopy: Bool = true,
                     notice: String? = "Datos actualizados desde tu cuenta") {
        if keepLocalCopy, let local = localBackupDirectory, let raw = Backup.encode(data) {
            try? Backup.writeSnapshot(raw, prefix: Backup.beforeSyncPrefix, in: local)
        }
        applyingRemote = true
        data = remote
        applyingRemote = false
        saveNow()
        rescheduleAllNotifications()
        if let notice { show(notice, icon: "arrow.triangle.2.circlepath") }
    }

    /// Tarjeta «Elige qué versión conservar» en Inicio.
    /// Si a la vez hace falta actualizar Life OS, solo se muestra «Actualiza Life OS»:
    /// el conflicto no se puede comparar hasta actualizar.
    var showsSyncConflictCard: Bool { syncState.conflict != nil && syncState.paused == nil && canSync }

    /// Nombre de este dispositivo (para decir «otro dispositivo» si el de tu cuenta se llama igual).
    var syncDeviceName: String { syncEnvironment?.device ?? "" }
}
