import Foundation

// MARK: - Copias de seguridad
//
// Dos niveles, sin cuentas ni servidores:
//   • En el iPhone: Documentos/Copias guarda una copia por día (las últimas 7).
//     Se ve en Archivos → En mi iPhone → Life OS → Copias.
//   • En una carpeta que eliges (normalmente de iCloud Drive): la copia más reciente
//     y una por día (las últimas 14). Así los datos sobreviven si borras la app o
//     cambias de iPhone. Se usa el selector de carpetas de iOS, que funciona también
//     con un Apple ID gratuito (no hace falta el permiso de iCloud de una cuenta de pago).
// Las copias se escriben al salir de la app y cuando pulsas «Hacer copia ahora».

enum Backup {
    static let latestName = "LifeOS-copia.json"
    static let datedPrefix = "LifeOS-copia-"
    static let beforeRestoreName = "LifeOS-antes-de-restaurar.json"
    static let keepLocal = 7
    static let keepFolder = 14

    /// Claves de UserDefaults (son de este iPhone, no forman parte de los datos).
    enum Key {
        static let folderBookmark = "backup.folderBookmark"
        static let folderName = "backup.folderName"
        static let lastFolderBackup = "backup.lastFolder"
        static let lastError = "backup.lastError"
    }

    /// JSON legible, con fechas ISO 8601 (el mismo formato que «Exportar mis datos»).
    static func encode(_ data: AppData) -> Data? {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return try? enc.encode(data)
    }

    /// Lee una copia. Acepta el formato de las copias (ISO 8601) y el del archivo interno
    /// de la app. Rechaza archivos que no parecen datos de Life OS, para no restaurar
    /// por error un JSON cualquiera (se abriría como una app vacía).
    static func decode(_ raw: Data) -> AppData? {
        guard let object = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] else { return nil }
        // Una copia de una versión más nueva de Life OS no se entiende del todo:
        // restaurarla perdería datos. Se rechaza (ver `isFromNewerVersion`).
        guard !isFromNewerVersion(raw) else { return nil }
        let known: Set<String> = ["events", "reminders", "habits", "routines", "sessions", "templates", "userName", "seeded"]
        guard !known.isDisjoint(with: object.keys) else { return nil }
        // AppData tolera campos que no puede leer (los deja vacíos): con el formato de fecha
        // equivocado el archivo «se abre» pero sin eventos ni hábitos. Probamos los dos
        // formatos y nos quedamos con el que recupera más cosas.
        let iso = JSONDecoder()
        iso.dateDecodingStrategy = .iso8601
        let candidates = [iso, JSONDecoder()].compactMap { try? $0.decode(AppData.self, from: raw) }
        return candidates.max { itemCount($0) < itemCount($1) }
    }

    /// ¿Es de un formato más nuevo que el que entiende esta app?
    static func isFromNewerVersion(_ raw: Data) -> Bool {
        AppData.formatVersion(of: raw) > AppData.currentFormatVersion
    }

    static func itemCount(_ d: AppData) -> Int {
        d.events.count + d.reminders.count + d.habits.count + d.routines.count + d.challenges.count
            + d.templates.count + d.sessions.count + d.bodyWeights.count + d.detoxSessions.count
    }

    static func datedName(for date: Date) -> String { "\(datedPrefix)\(DayKey.of(date)).json" }

    /// Copias diarias de una carpeta, de la más nueva a la más antigua.
    static func datedBackups(in dir: URL) -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.lastPathComponent.hasPrefix(datedPrefix) && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// Escribe la copia de hoy (y, si se pide, la más reciente) y borra las copias diarias
    /// que sobran. Usa NSFileCoordinator para convivir con iCloud Drive.
    static func write(_ raw: Data, to dir: URL, keep: Int, includeLatest: Bool, now: Date = Date()) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var targets = [dir.appendingPathComponent(datedName(for: now))]
        if includeLatest { targets.append(dir.appendingPathComponent(latestName)) }
        for url in targets { try coordinatedWrite(raw, to: url) }
        for old in datedBackups(in: dir).dropFirst(max(keep, 1)) {
            try? FileManager.default.removeItem(at: old)
        }
    }

    /// Copias que se guardan antes de sustituir datos (al sincronizar). Cada una con
    /// nombre propio con fecha y hora, nunca se pisan entre sí; se conservan las
    /// `keepSnapshots` más recientes de cada tipo. La rotación de copias diarias no
    /// las toca (no empiezan por `datedPrefix`).
    static let beforeSyncPrefix = "LifeOS-antes-de-sincronizar-"
    static let replacedAccountPrefix = "LifeOS-cuenta-sustituida-"
    /// La versión que no elegiste en un conflicto. La fecha del nombre es la de esa
    /// versión (AAAA-MM-DD-HHMM, sin tildes); si coinciden dos, se añade -2, -3…
    static let discardedAccountPrefix = "LifeOS-descartada-cuenta-"
    static let discardedDevicePrefix = "LifeOS-descartada-este-iPhone-"
    /// Las versiones descartadas no se borran nunca solas: la app te dice dónde está la otra.
    static let keepDiscarded = Int.max
    static let keepSnapshots = 10

    @discardableResult
    static func writeSnapshot(_ raw: Data, prefix: String, in dir: URL, keep: Int = keepSnapshots,
                              now: Date = Date(), timeFormat: String = "HHmmss") throws -> URL {
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = timeFormat
        f.calendar = Calendar.app
        f.timeZone = Calendar.app.timeZone
        let stamp = "\(DayKey.of(now))-\(f.string(from: now))"
        var url = dir.appendingPathComponent("\(prefix)\(stamp).json")
        var n = 2
        while fm.fileExists(atPath: url.path) {
            url = dir.appendingPathComponent("\(prefix)\(stamp)-\(n).json")
            n += 1
        }
        try raw.write(to: url, options: .atomic)
        for old in snapshots(prefix: prefix, in: dir).dropFirst(max(keep, 1)) {
            try? fm.removeItem(at: old)
        }
        return url
    }

    /// Copias de un tipo, de la más nueva a la más antigua.
    static func snapshots(prefix: String, in dir: URL) -> [URL] {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        func date(_ url: URL) -> Date {
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
        return files.filter { $0.lastPathComponent.hasPrefix(prefix) && $0.pathExtension == "json" }
            .sorted { (date($0), $0.lastPathComponent) > (date($1), $1.lastPathComponent) }
    }

    static func coordinatedWrite(_ raw: Data, to url: URL) throws {
        var coordError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordError) { target in
            do { try raw.write(to: target, options: .atomic) } catch { writeError = error }
        }
        if let error = coordError ?? writeError { throw error }
    }

    static func coordinatedRead(_ url: URL) throws -> Data {
        var coordError: NSError?
        var result: Result<Data, Error> = .failure(CocoaError(.fileReadUnknown))
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordError) { target in
            result = Result { try Data(contentsOf: target) }
        }
        if let coordError { throw coordError }
        return try result.get()
    }
}

extension AppStore {
    /// Documentos/Copias (nil en memoria: diagnóstico y pruebas no escriben en disco).
    var localBackupDirectory: URL? {
        dataFileURL?.deletingLastPathComponent().appendingPathComponent("Copias", isDirectory: true)
    }

    /// Carpeta elegida para las copias (resuelta desde el marcador guardado).
    var backupFolderURL: URL? {
        guard storage == .documents,
              let bookmark = UserDefaults.standard.data(forKey: Backup.Key.folderBookmark) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil,
                                 bookmarkDataIsStale: &stale) else { return nil }
        if stale, let fresh = try? withSecurityScope(url, { try url.bookmarkData() }) {
            UserDefaults.standard.set(fresh, forKey: Backup.Key.folderBookmark)
        }
        return url
    }

    /// Guarda la carpeta elegida y hace la primera copia en ella. Devuelve si salió bien.
    @discardableResult
    func setBackupFolder(_ url: URL) -> Bool {
        guard storage == .documents else { return false }
        do {
            let bookmark = try withSecurityScope(url) { try url.bookmarkData() }
            UserDefaults.standard.set(bookmark, forKey: Backup.Key.folderBookmark)
            UserDefaults.standard.set(url.lastPathComponent, forKey: Backup.Key.folderName)
        } catch {
            UserDefaults.standard.set("No se pudo usar esa carpeta: \(error.localizedDescription)", forKey: Backup.Key.lastError)
            return false
        }
        return backUpNow()
    }

    func clearBackupFolder() {
        for key in [Backup.Key.folderBookmark, Backup.Key.folderName, Backup.Key.lastFolderBackup, Backup.Key.lastError] {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    /// Copia en el iPhone y, si hay carpeta elegida, también en ella.
    /// Devuelve false si la copia en la carpeta falló (el motivo queda en «backup.lastError»).
    @discardableResult
    func backUpNow() -> Bool {
        // Con un problema al abrir tus datos sin resolver no se escriben copias:
        // pisarían las buenas con datos vacíos.
        guard storage == .documents, dataIsSafeToShare, let raw = Backup.encode(data) else { return false }
        if let local = localBackupDirectory {
            try? Backup.write(raw, to: local, keep: Backup.keepLocal, includeLatest: false)
        }
        guard let folder = backupFolderURL else { return true }
        do {
            try withSecurityScope(folder) {
                try Backup.write(raw, to: folder, keep: Backup.keepFolder, includeLatest: true)
            }
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Backup.Key.lastFolderBackup)
            UserDefaults.standard.removeObject(forKey: Backup.Key.lastError)
            return true
        } catch {
            UserDefaults.standard.set("La última copia falló: \(error.localizedDescription)", forKey: Backup.Key.lastError)
            return false
        }
    }

    enum BackupRead {
        case ok(AppData)
        /// No es una copia de Life OS o no se puede abrir.
        case invalid
        /// Es de una versión más nueva de Life OS: hay que actualizar para restaurarla.
        case newerVersion
    }

    /// Lee una copia elegida en Archivos.
    func readBackupResult(at url: URL) -> BackupRead {
        guard let raw = try? withSecurityScope(url, { try Backup.coordinatedRead(url) }) else { return .invalid }
        if Backup.isFromNewerVersion(raw) { return .newerVersion }
        return Backup.decode(raw).map(BackupRead.ok) ?? .invalid
    }

    /// Lee una copia elegida en Archivos. Devuelve nil si no es una copia válida.
    func readBackup(at url: URL) -> AppData? {
        if case .ok(let d) = readBackupResult(at: url) { return d }
        return nil
    }

    /// Sustituye los datos por los de una copia. Antes guarda los actuales en
    /// Copias/LifeOS-antes-de-restaurar.json y ofrece «Deshacer».
    func restore(_ restored: AppData) {
        if let local = localBackupDirectory, let raw = Backup.encode(data) {
            try? FileManager.default.createDirectory(at: local, withIntermediateDirectories: true)
            try? raw.write(to: local.appendingPathComponent(Backup.beforeRestoreName), options: .atomic)
        }
        keepAccountCopyOnNextUpload = true
        undoable("Copia restaurada", icon: "clock.arrow.circlepath") {
            var d = restored
            d.onboarded = true
            d.seeded = true
            data = d
        }
        rescheduleAllNotifications()
    }

    private func withSecurityScope<T>(_ url: URL, _ body: () throws -> T) throws -> T {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        return try body()
    }
}
