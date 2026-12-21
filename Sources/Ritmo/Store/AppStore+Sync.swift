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
    private var memory: [String: Any] = [:]

    init(defaults: UserDefaults?) { self.defaults = defaults }
    static func inMemory() -> SyncLedger { SyncLedger(defaults: nil) }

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
    var dirty: Bool {
        get { get(AppStore.SyncKey.dirty) as? Bool ?? false }
        set { put(newValue, AppStore.SyncKey.dirty) }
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
    /// «Ahora no» en la tarjeta de Inicio la oculta hasta esta fecha.
    var pauseCardHiddenUntil: Date? {
        get { (get(AppStore.SyncKey.pauseCardHiddenUntil) as? Double).map { Date(timeIntervalSince1970: $0) } }
        set { put(newValue?.timeIntervalSince1970, AppStore.SyncKey.pauseCardHiddenUntil) }
    }

    /// Olvida la cuenta (cerrar sesión, cambiar de cuenta…).
    func forgetAccount() {
        stamp = nil; digest = nil; user = nil; lastSync = nil; pause = nil; pauseCardHiddenUntil = nil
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
            ledger: SyncLedger(defaults: .standard),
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
    func noteLocalChangeForSync() {
        guard !applyingRemote, let env = syncEnvironment else { return }
        env.ledger.dirty = true
        env.ledger.localModified = Date()
        guard canSync, env.autoSync else { return }
        scheduleSync(after: env.autoSyncDelay)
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

    /// Al abrir: recupera la pausa por versión que quedó apuntada.
    func restoreSyncPause() {
        syncState.paused = syncEnvironment?.ledger.pause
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

    /// Huella de tus datos tal como están ahora (lo que se subiría).
    private var currentSyncDigest: String? { SyncService.payload(data).map(SyncService.digest) }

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
                if remoteDigest == digest || remoteDigest == ledger.pendingUploadDigest {
                    ledger.stamp = remote.stamp
                    ledger.digest = remoteDigest
                    dirty = remoteDigest != digest
                    ledger.dirty = dirty
                }
            }
            ledger.pendingUploadDigest = nil
            let merged = remote.flatMap { SyncService.mergedReporting(remote: $0.payload, keepingDeviceFieldsOf: data) }
            if let merged, merged.dropped > 0 {
                // Algo de tu cuenta no se puede leer aquí: ni se baja (se perdería) ni se pisa.
                syncState.error = DataTexts.syncAccountItemsUnreadable
                return false
            }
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
                let stamp = try await env.transport.upload(payload, userID: account.userID,
                                                           device: env.device, token: account.accessToken)
                ledger.pendingUploadDigest = nil
                ledger.stamp = stamp
                ledger.digest = digest
                keepAccountCopyOnNextUpload = false
                // Solo cuenta como subido si lo subido es lo que hay ahora.
                if currentSyncDigest == digest {
                    ledger.dirty = false
                } else {
                    ledger.dirty = true
                    syncAgain = true
                }
            case .download:
                guard let remote, remoteData != nil else { throw SyncService.SyncError.invalidResponse }
                // Nunca se baja encima de cambios hechos mientras se leía la cuenta:
                // se repite la pasada y esos cambios cuentan como pendientes.
                guard currentSyncDigest == digest else {
                    ledger.dirty = true
                    syncAgain = true
                    break
                }
                // Salud y Tiempo de uso, tal como están ahora (pueden haber cambiado mientras tanto).
                guard let fresh = SyncService.merged(remote: remote.payload, keepingDeviceFieldsOf: data) else {
                    throw SyncService.SyncError.invalidResponse
                }
                applyRemote(fresh)
                ledger.stamp = remote.stamp
                ledger.digest = currentSyncDigest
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
    func applyRemote(_ remote: AppData) {
        if let local = localBackupDirectory, let raw = Backup.encode(data) {
            try? Backup.writeSnapshot(raw, prefix: Backup.beforeSyncPrefix, in: local)
        }
        applyingRemote = true
        data = remote
        applyingRemote = false
        saveNow()
        rescheduleAllNotifications()
        show("Datos actualizados desde tu cuenta", icon: "arrow.triangle.2.circlepath")
    }
}
