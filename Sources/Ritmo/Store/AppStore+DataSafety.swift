import Foundation
import os

// MARK: - Arranque seguro
//
// Al abrir la app se lee `ritmo.json`:
//   • No existe → instalación nueva: se siembran los datos de ejemplo.
//   • No se puede interpretar (dañado, cortado…) → se aparta a Copias con un nombre
//     propio (`LifeOS-no-se-pudo-abrir-AAAA-MM-DD.json`), que la rotación de copias
//     diarias no borra. No se siembra nada, no se hacen copias ni se sincroniza hasta
//     que eliges qué hacer.
//   • No se puede leer (por ejemplo, el iPhone aún no se ha desbloqueado) → se deja
//     donde está y no se escribe encima en esta sesión.
//   • Se lee, pero algún elemento suelto no → se descarta ese elemento, se guarda el
//     original en Copias antes de reescribir el archivo y se avisa una vez.

enum DataLog {
    static let logger = Logger(subsystem: "com.ritmo.planner", category: "datos")
}

enum DataProblem: Equatable {
    /// El archivo no se pudo interpretar; está apartado en `setAside` (Copias).
    case unreadable(setAside: URL)
    /// El archivo no se pudo leer; sigue en su sitio y no se escribe encima.
    case locked
}

struct DataLoadOutcome {
    /// nil si no había archivo o no se pudo leer.
    var data: AppData?
    var problem: DataProblem?
    /// Elementos descartados por tipo (clave del JSON: "reminders", "habits"…).
    var dropped: [String: Int] = [:]
    /// Copia del original guardada en Copias antes de reescribirlo.
    var keptOriginal: URL?
    /// Versión del formato del archivo (1 si no la tiene).
    var fileFormat = AppData.currentFormatVersion

    var droppedTotal: Int { dropped.values.reduce(0, +) }
    /// Solo una instalación nueva (sin archivo) recibe datos de ejemplo.
    var shouldSeed: Bool { data == nil && problem == nil }
}

enum DataLoad {
    static let unreadablePrefix = "LifeOS-no-se-pudo-abrir-"
    static let droppedPrefix = "LifeOS-antes-de-descartar-"
    static let newerPrefix = "LifeOS-version-mas-nueva-"

    static func load(fileURL: URL, backupDir: URL, now: Date = Date()) -> DataLoadOutcome {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return DataLoadOutcome() }
        let raw: Data
        do {
            raw = try Data(contentsOf: fileURL)
        } catch {
            DataLog.logger.error("No se pudo leer ritmo.json: \(error.localizedDescription, privacy: .public)")
            return DataLoadOutcome(problem: .locked)
        }
        guard let (decoded, log) = AppData.decodeReporting(raw) else {
            DataLog.logger.error("ritmo.json no se puede interpretar (\(raw.count) bytes): se aparta a Copias")
            do {
                let dest = try setAside(fileURL, prefix: unreadablePrefix, in: backupDir, now: now, move: true)
                return DataLoadOutcome(problem: .unreadable(setAside: dest))
            } catch {
                // Si no se puede apartar, al menos no se escribe encima.
                DataLog.logger.error("No se pudo apartar ritmo.json: \(error.localizedDescription, privacy: .public)")
                return DataLoadOutcome(problem: .locked)
            }
        }
        var outcome = DataLoadOutcome(data: decoded, dropped: log.dropped)
        outcome.fileFormat = AppData.formatVersion(of: raw)
        if log.total > 0 {
            outcome.keptOriginal = try? setAside(fileURL, prefix: droppedPrefix, in: backupDir, now: now, move: false)
        } else if outcome.fileFormat > AppData.currentFormatVersion {
            // Archivo de una versión más nueva de la app (p. ej. al volver a una anterior):
            // se abre con lo que se entiende y el original queda a salvo en Copias.
            outcome.keptOriginal = try? setAside(fileURL, prefix: newerPrefix, in: backupDir, now: now, move: false)
        }
        return outcome
    }

    /// Mueve (o copia) el archivo a `dir` con un nombre que no pisa otro existente.
    static func setAside(_ url: URL, prefix: String, in dir: URL, now: Date, move: Bool) throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        var dest = dir.appendingPathComponent("\(prefix)\(DayKey.of(now)).json")
        if fm.fileExists(atPath: dest.path) {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "HHmmss"
            dest = dir.appendingPathComponent("\(prefix)\(DayKey.of(now))-\(f.string(from: now)).json")
            if fm.fileExists(atPath: dest.path) {
                dest = dir.appendingPathComponent("\(prefix)\(DayKey.of(now))-\(UUID().uuidString.prefix(8)).json")
            }
        }
        if move { try fm.moveItem(at: url, to: dest) } else { try fm.copyItem(at: url, to: dest) }
        return dest
    }
}

extension AppStore {
    /// Mientras haya un problema sin resolver no se escriben copias ni se sincroniza.
    var dataIsSafeToShare: Bool { dataProblem == nil }

    /// Si el archivo no se pudo leer, no se escribe encima.
    var writesBlocked: Bool { dataProblem == .locked }

    /// Muestra (una vez) el aviso pendiente del arranque.
    func showPendingDataNotice() {
        guard let notice = pendingDataNotice else { return }
        pendingDataNotice = nil
        show(notice, icon: "exclamationmark.triangle.fill")
    }

    /// Última copia de Copias que se puede abrir.
    func latestReadableBackup() -> (date: String, data: AppData)? {
        guard let dir = localBackupDirectory else { return nil }
        for url in Backup.datedBackups(in: dir) {
            if let raw = try? Data(contentsOf: url), let d = Backup.decode(raw) {
                let day = url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: Backup.datedPrefix, with: "")
                return (day, d)
            }
        }
        return nil
    }

    /// Resolver con una copia (la última o una elegida en Archivos).
    func resolveDataProblem(restoring backup: AppData) {
        dataProblem = nil
        var d = backup
        d.onboarded = true
        d.seeded = true
        data = d
        saveNow()
        rescheduleAllNotifications()
        Task { await syncNow() }
    }

    /// Resolver empezando de cero. Con cuenta, se desactiva la sincronización en este
    /// iPhone para no vaciar tu cuenta con unos datos vacíos.
    func resolveDataProblemStartingFresh() {
        if let env = syncEnvironment, env.isSignedIn() {
            env.ledger.enabled = false
        }
        dataProblem = nil
        var d = AppData()
        d.appearance = data.appearance
        d.onboarded = true
        d.seeded = true
        data = d
        saveNow()
        objectWillChange.send()
    }

    /// Resolver trayendo lo que hay en tu cuenta. Devuelve un texto de error si no se pudo.
    func resolveDataProblemFromAccount() async -> String? {
        guard let env = syncEnvironment, env.isSignedIn(), let account = await env.account() else {
            return DataTexts.recoveryNoAccount
        }
        do {
            guard let remote = try await env.transport.fetch(userID: account.userID, token: account.accessToken) else {
                return DataTexts.recoveryAccountEmpty
            }
            let info = SyncService.formatInfo(of: remote.payload)
            if info.format > AppData.currentFormatVersion {
                setSyncPause(SyncPause(remoteFormat: info.format, remoteApp: info.app), env)
                return DataTexts.updateMessage(remoteApp: info.app, localApp: env.appVersion)
            }
            guard let merged = SyncService.mergedReporting(remote: remote.payload, keepingDeviceFieldsOf: data),
                  merged.dropped == 0 else {
                return DataTexts.syncAccountItemsUnreadable
            }
            let remoteData = merged.data
            dataProblem = nil
            applyRemote(remoteData)
            let ledger = env.ledger
            ledger.user = account.userID
            ledger.stamp = remote.stamp
            ledger.digest = SyncService.payload(data).map(SyncService.digest)
            ledger.dirty = false
            ledger.enabled = true
            objectWillChange.send()
            return nil
        } catch {
            return (error as? LocalizedError)?.errorDescription ?? DataTexts.recoveryOffline
        }
    }

    /// Vuelve a intentar leer el archivo (cuando no se pudo leer al abrir).
    func retryLoadingData() {
        guard let url = dataFileURL, let dir = localBackupDirectory else { return }
        let outcome = DataLoad.load(fileURL: url, backupDir: dir)
        guard outcome.problem != .locked else { return }
        dataProblem = outcome.problem
        droppedOnLoad = outcome.dropped
        if let loaded = outcome.data {
            applyingRemote = true // no cuenta como cambio tuyo
            data = loaded
            applyingRemote = false
            rescheduleAllNotifications()
        } else if outcome.problem != nil {
            data.seeded = true
            data.onboarded = true
        }
    }
}
