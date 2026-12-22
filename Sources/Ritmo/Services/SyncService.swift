import Foundation
import CryptoKit

// MARK: - Sincronización con la cuenta (Supabase)
//
// Tus datos de Life OS se guardan como un documento JSON en la tabla
// `public.user_data` (una fila por usuario; las reglas RLS impiden leer o
// escribir las de otros y, además, la app pide solo su fila y rechaza cualquier
// otra). Se sube al cambiar algo y se baja al abrir la app.
// No se comparan relojes. Si solo cambió un lado, gana ese. Si cambiaron los
// dos (hay cambios tuyos sin subir y tu cuenta cambió desde otro dispositivo),
// la sincronización se pausa en este iPhone y se pregunta qué versión conservar;
// la otra se guarda en Copias. Los cambios que hace la app sola no cuentan.
// Al bajar, lo de aquí se guarda antes en Copias (`LifeOS-antes-de-sincronizar-…`).
// Ver `decide`, `syncPass` y `resolveSyncConflict`.
// Lo propio de cada dispositivo (Salud y Tiempo de uso) no se sube.

enum SyncService {
    struct Remote {
        var payload: Data
        /// Marca del servidor tal cual (texto), para saber si cambió.
        var stamp: String
        var updatedAt: Date
        /// Dispositivo que subió esta versión (si lo apuntó).
        var device: String? = nil
    }

    enum SyncError: LocalizedError {
        case server(Int, String)
        case invalidResponse
        /// El servidor devolvió datos que no son del usuario con sesión.
        case foreignRow
        var errorDescription: String? {
            switch self {
            case .server(let code, let m): "El servidor respondió \(code)\(m.isEmpty ? "" : ": \(m)")"
            case .invalidResponse: "Respuesta inesperada del servidor"
            case .foreignRow: DataTexts.syncForeignRow
            }
        }
    }

    /// Campos que son de cada dispositivo y no se sincronizan.
    static let deviceOnlyKeys: Set<String> = ["health", "healthLinked", "screenTimeLinked", "usage"]

    // MARK: Datos ↔ JSON

    /// Datos sobre lo subido que no son tus datos (no cuentan en la huella). La versión
    /// del formato tampoco: así la huella guardada por versiones anteriores (que no la
    /// tenían) sigue valiendo y un cambio de Salud no cuenta como cambio tuyo.
    static let appVersionKey = "appVersion"
    static let metaKeys: Set<String> = [appVersionKey, AppData.formatVersionKey]

    /// Lo que se sube: tus datos sin lo propio del dispositivo, con claves ordenadas.
    /// Lleva la versión del formato y, si se indica, la versión de la app que lo subió
    /// (para poder decir «tu cuenta tiene datos de Life OS X.Y»).
    static func payload(_ data: AppData, appVersion: String? = nil) -> Data? {
        guard let raw = try? JSONEncoder().encode(data),
              var object = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] else { return nil }
        for key in deviceOnlyKeys { object.removeValue(forKey: key) }
        if let appVersion { object[appVersionKey] = appVersion }
        return try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    /// Versión del formato y de la app de unos datos subidos.
    static func formatInfo(of payload: Data) -> (format: Int, app: String?) {
        let object = (try? JSONSerialization.jsonObject(with: payload)) as? [String: Any]
        return (AppData.formatVersion(of: payload), object?[appVersionKey] as? String)
    }

    /// Huella de los datos para saber si cambiaron. Las listas de números o
    /// textos se ordenan antes, porque los conjuntos (días de la semana…) salen
    /// en distinto orden cada vez que se abre la app. La versión de la app no cuenta.
    static func digest(_ payload: Data) -> String {
        var json = try? JSONSerialization.jsonObject(with: payload)
        if var object = json as? [String: Any] {
            for key in metaKeys { object.removeValue(forKey: key) }
            json = object
        }
        let canonical = json
            .map(canonicalize)
            .flatMap { try? JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys, .fragmentsAllowed]) } ?? payload
        return SHA256.hash(data: canonical).map { String(format: "%02x", $0) }.joined()
    }

    private static func canonicalize(_ value: Any) -> Any {
        if let dict = value as? [String: Any] { return dict.mapValues(canonicalize) }
        if let array = value as? [Any] {
            let items = array.map(canonicalize)
            if let numbers = items as? [NSNumber], !(items.first is [String: Any]) {
                return numbers.sorted { $0.doubleValue < $1.doubleValue }
            }
            if let strings = items as? [String] { return strings.sorted() }
            return items
        }
        return value
    }

    /// Datos de la nube con lo propio de este dispositivo (Salud, Tiempo de uso).
    static func merged(remote payload: Data, keepingDeviceFieldsOf local: AppData) -> AppData? {
        mergedReporting(remote: payload, keepingDeviceFieldsOf: local)?.data
    }

    /// Igual, diciendo cuántos elementos de tu cuenta no se pudieron leer.
    static func mergedReporting(remote payload: Data, keepingDeviceFieldsOf local: AppData) -> (data: AppData, dropped: Int)? {
        guard let (decoded, log) = AppData.decodeReporting(payload) else { return nil }
        var remote = decoded
        remote.health = local.health
        remote.healthLinked = local.healthLinked
        remote.screenTimeLinked = local.screenTimeLinked
        remote.usage = local.usage
        remote.onboarded = true
        remote.seeded = true
        return (remote, log.total)
    }

    // MARK: Decisión

    enum Decision: Equatable { case nothing, upload, download }

    /// Qué hacer al comparar este dispositivo con la cuenta.
    /// - knownStamp: la última versión de la cuenta que este dispositivo conoce (nil = nunca sincronizó).
    /// - dirty: hay cambios aquí sin subir.
    ///
    /// Nunca se baja encima de cambios sin subir. Si los dos lados cambiaron de verdad,
    /// `syncPass` pausa y pregunta antes de llegar aquí; si llega con la cuenta cambiada
    /// y cambios aquí es que la cuenta solo cambió de marca (mismo contenido que se conocía).
    static func decide(remoteStamp: String?, knownStamp: String?, dirty: Bool,
                       localItems: Int, remoteItems: Int) -> Decision {
        guard let remoteStamp else { return localItems > 0 || dirty ? .upload : .nothing }
        if knownStamp == nil {
            // Primera vez en este dispositivo: manda lo que ya hay en tu cuenta
            // (lo de este dispositivo se guarda antes en Copias). Solo se sube si
            // la cuenta está vacía y aquí hay datos.
            return remoteItems == 0 && localItems > 0 ? .upload : .download
        }
        if remoteStamp == knownStamp { return dirty ? .upload : .nothing }
        // La cuenta cambió desde otro dispositivo.
        return dirty ? .upload : .download
    }

    // MARK: Red

    /// Petición a la API REST de Supabase. `path` ya lleva los filtros.
    private static func request(_ path: String, token: String) -> URLRequest {
        var req = URLRequest(url: URL(string: path, relativeTo: AuthService.projectURL)!)
        req.setValue(AuthService.publishableKey, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 30
        return req
    }

    private static func check(_ response: URLResponse, _ data: Data) throws {
        guard let http = response as? HTTPURLResponse else { throw SyncError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            throw SyncError.server(http.statusCode, (json?["message"] as? String) ?? "")
        }
    }

    /// Ruta de lectura de `user_data` filtrada por el usuario con sesión.
    /// No se confía solo en RLS: se pide únicamente la fila propia.
    static func readPath(select: String, userID: String) -> String {
        let uid = userID.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-"))) ?? userID
        return "/rest/v1/user_data?select=\(select)&user_id=eq.\(uid)"
    }

    /// De las filas recibidas, la del usuario con sesión. Si llega alguna fila
    /// de otro usuario (o sin dueño), se rechaza la respuesta entera: algo falla
    /// en el servidor y no se debe tocar nada con esos datos.
    static func ownRow(in rows: [[String: Any]], userID: String) throws -> [String: Any]? {
        for row in rows {
            guard let owner = row["user_id"] as? String, owner.lowercased() == userID.lowercased() else {
                throw SyncError.foreignRow
            }
        }
        return rows.first
    }

    /// Solo la marca de la cuenta (barato, para saber si hay algo nuevo).
    static func fetchStamp(userID: String, token: String, session: URLSession = .shared) async throws -> String? {
        let req = request(readPath(select: "user_id,updated_at", userID: userID), token: token)
        let (data, response) = try await session.data(for: req)
        try check(response, data)
        guard let rows = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { throw SyncError.invalidResponse }
        return try ownRow(in: rows, userID: userID)?["updated_at"] as? String
    }

    static func fetch(userID: String, token: String, session: URLSession = .shared) async throws -> Remote? {
        let req = request(readPath(select: "user_id,data,updated_at,device", userID: userID), token: token)
        let (data, response) = try await session.data(for: req)
        try check(response, data)
        guard let rows = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { throw SyncError.invalidResponse }
        guard let row = try ownRow(in: rows, userID: userID) else { return nil }
        guard let object = row["data"], let stamp = row["updated_at"] as? String,
              let payload = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else {
            throw SyncError.invalidResponse
        }
        return Remote(payload: payload, stamp: stamp, updatedAt: parseDate(stamp) ?? Date(), device: row["device"] as? String)
    }

    /// Sube los datos (crea o sustituye la fila del usuario). Devuelve la marca nueva.
    static func upload(_ payload: Data, userID: String, device: String, token: String,
                       session: URLSession = .shared) async throws -> String {
        var req = request("/rest/v1/user_data?on_conflict=user_id", token: token)
        req.httpMethod = "POST"
        req.setValue("resolution=merge-duplicates,return=representation", forHTTPHeaderField: "Prefer")
        let object = try JSONSerialization.jsonObject(with: payload)
        req.httpBody = try JSONSerialization.data(withJSONObject: [["user_id": userID, "data": object, "device": device]])
        let (data, response) = try await session.data(for: req)
        try check(response, data)
        guard let rows = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]],
              let stamp = try ownRow(in: rows, userID: userID)?["updated_at"] as? String else { throw SyncError.invalidResponse }
        return stamp
    }

    /// Fechas de Postgres: «2026-12-21T16:40:00.123456+00:00».
    static func parseDate(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: s) { return d }
        // Microsegundos (6 decimales): se recortan a milisegundos.
        if let dot = s.firstIndex(of: "."), let tz = s[dot...].firstIndex(where: { $0 == "+" || $0 == "-" || $0 == "Z" }) {
            let frac = s[s.index(after: dot)..<tz].prefix(3)
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return f.date(from: String(s[..<dot]) + "." + frac + String(s[tz...]))
        }
        return nil
    }
}

// MARK: - Transporte

/// Cómo habla la sincronización con el servidor. En la app es Supabase; en el
/// diagnóstico, una red simulada (así se prueba `syncNow` de principio a fin).
@MainActor
protocol SyncTransport: AnyObject {
    func fetch(userID: String, token: String) async throws -> SyncService.Remote?
    func upload(_ payload: Data, userID: String, device: String, token: String) async throws -> String
}

@MainActor
final class SupabaseSyncTransport: SyncTransport {
    let session: URLSession
    init(session: URLSession = .shared) { self.session = session }

    func fetch(userID: String, token: String) async throws -> SyncService.Remote? {
        try await SyncService.fetch(userID: userID, token: token, session: session)
    }

    func upload(_ payload: Data, userID: String, device: String, token: String) async throws -> String {
        try await SyncService.upload(payload, userID: userID, device: device, token: token, session: session)
    }
}
