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
    }

    static let syncBackupName = "LifeOS-antes-de-sincronizar.json"

    private var defaults: UserDefaults { .standard }

    var syncEnabled: Bool {
        get { defaults.object(forKey: SyncKey.enabled) as? Bool ?? true }
        set {
            defaults.set(newValue, forKey: SyncKey.enabled)
            objectWillChange.send()
            if newValue { Task { await syncNow() } }
        }
    }

    /// Solo con tus datos reales, con sesión iniciada y la sincronización activada.
    var canSync: Bool { storage == .documents && syncEnabled && AuthService.shared.isSignedIn }

    var lastSyncDate: Date? {
        syncState.lastSync ?? (defaults.object(forKey: SyncKey.lastSync) as? Double).map { Date(timeIntervalSince1970: $0) }
    }

    /// Llamado en cada cambio de `data`: lo apunta y sube a los pocos segundos.
    func noteLocalChangeForSync() {
        guard !applyingRemote, storage == .documents else { return }
        defaults.set(true, forKey: SyncKey.dirty)
        defaults.set(Date().timeIntervalSince1970, forKey: SyncKey.localModified)
        guard canSync else { return }
        syncTask?.cancel()
        syncTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            await self?.syncNow()
        }
    }

    /// Al cerrar sesión: este dispositivo olvida la nube (tus datos se quedan aquí).
    func resetSync() {
        for key in [SyncKey.stamp, SyncKey.digest, SyncKey.user, SyncKey.lastSync] { defaults.removeObject(forKey: key) }
        syncState = SyncState()
    }

    /// Compara con la nube y sube o baja lo que toque.
    func syncNow() async {
        guard canSync, !syncState.running else { return }
        syncState.running = true
        defer { syncState.running = false }
        let auth = AuthService.shared
        await auth.refreshIfNeeded()
        guard let account = auth.account else { return }
        do {
            if defaults.string(forKey: SyncKey.user) != account.userID {
                // Otra cuenta (o la primera vez): se empieza de cero.
                for key in [SyncKey.stamp, SyncKey.digest] { defaults.removeObject(forKey: key) }
                defaults.set(account.userID, forKey: SyncKey.user)
            }
            guard let payload = SyncService.payload(data) else { throw SyncService.SyncError.invalidResponse }
            let digest = SyncService.digest(payload)
            var dirty = defaults.bool(forKey: SyncKey.dirty)
            // Solo cambió algo propio del dispositivo (Salud…): no hay nada que subir.
            if dirty && digest == defaults.string(forKey: SyncKey.digest) {
                dirty = false
                defaults.set(false, forKey: SyncKey.dirty)
            }
            let remote = try await SyncService.fetch(token: account.accessToken)
            let remoteData = remote.flatMap { SyncService.merged(remote: $0.payload, keepingDeviceFieldsOf: data) }
            let localModified = (defaults.object(forKey: SyncKey.localModified) as? Double).map { Date(timeIntervalSince1970: $0) }
            let decision = SyncService.decide(
                remoteStamp: remote?.stamp, knownStamp: defaults.string(forKey: SyncKey.stamp), dirty: dirty,
                localModified: localModified, remoteUpdated: remote?.updatedAt,
                localItems: Backup.itemCount(data), remoteItems: remoteData.map(Backup.itemCount) ?? 0)

            switch decision {
            case .upload:
                let stamp = try await SyncService.upload(payload, userID: account.userID,
                                                         device: UIDevice.current.name, token: account.accessToken)
                defaults.set(stamp, forKey: SyncKey.stamp)
                defaults.set(digest, forKey: SyncKey.digest)
                defaults.set(false, forKey: SyncKey.dirty)
            case .download:
                guard let remote, let remoteData else { throw SyncService.SyncError.invalidResponse }
                applyRemote(remoteData)
                defaults.set(remote.stamp, forKey: SyncKey.stamp)
                defaults.set(SyncService.payload(data).map(SyncService.digest), forKey: SyncKey.digest)
                defaults.set(false, forKey: SyncKey.dirty)
            case .nothing:
                if let remote { defaults.set(remote.stamp, forKey: SyncKey.stamp) }
            }
            let now = Date()
            defaults.set(now.timeIntervalSince1970, forKey: SyncKey.lastSync)
            syncState.lastSync = now
            syncState.error = nil
        } catch {
            syncState.error = (error as? LocalizedError)?.errorDescription ?? "Sin conexión. Se reintentará."
        }
    }

    /// Sustituye tus datos por los de la nube, guardando antes los de aquí en Copias.
    private func applyRemote(_ remote: AppData) {
        if let local = localBackupDirectory, let raw = Backup.encode(data) {
            try? FileManager.default.createDirectory(at: local, withIntermediateDirectories: true)
            try? raw.write(to: local.appendingPathComponent(Self.syncBackupName), options: .atomic)
        }
        applyingRemote = true
        data = remote
        applyingRemote = false
        saveNow()
        rescheduleAllNotifications()
        show("Datos actualizados desde tu cuenta", icon: "arrow.triangle.2.circlepath")
    }
}
