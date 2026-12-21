import Foundation
import Security
import CryptoKit

/// Cuenta de Life OS en Supabase (proyecto «life-os»).
/// Cliente mínimo de Supabase Auth por REST: código por correo y «Iniciar sesión con Apple».
/// La sesión se guarda en el llavero; los datos de la app siguen en el iPhone.
@MainActor
final class AuthService: ObservableObject {
    static let shared = AuthService(inMemory: RitmoApp.isUITesting)

    // Clave publicable: es pública por diseño (va en cualquier app cliente).
    nonisolated static let projectURL = URL(string: "https://jrqdfqmtfxqbfiiaxwaa.supabase.co")!
    nonisolated static let publishableKey = "sb_publishable_7z_2M3d5F2OqhqNzmVHoGQ_EWQhURzy"

    struct Account: Codable, Equatable {
        var userID: String
        var email: String?
        var provider: String   // "email" o "apple"
        var accessToken: String
        var refreshToken: String
        var expiresAt: Date
    }

    enum AuthError: LocalizedError {
        case server(String)
        case invalidResponse

        var errorDescription: String? {
            switch self {
            case .server(let m): m
            case .invalidResponse: "No se pudo conectar con el servidor. Inténtalo de nuevo."
            }
        }
    }

    @Published private(set) var account: Account?
    /// Error del último enlace del correo, para mostrarlo en la pantalla de acceso.
    @Published var lastError: String?
    /// Quien eligió «Continuar sin cuenta» no vuelve a ver la pantalla de acceso.
    @Published var skippedSignIn: Bool {
        didSet { UserDefaults.standard.set(skippedSignIn, forKey: Self.skipKey) }
    }

    var isSignedIn: Bool { account != nil }
    var needsSignIn: Bool { account == nil && !skippedSignIn }

    private static let skipKey = "auth.skipped"
    private static let keychainAccount = "life-os.session"
    private let session: URLSession

    init(session: URLSession = .shared, inMemory: Bool = false) {
        self.session = session
        if inMemory {
            account = nil
            skippedSignIn = true
        } else {
            account = Keychain.read(Self.keychainAccount).flatMap { try? JSONDecoder().decode(Account.self, from: $0) }
            skippedSignIn = UserDefaults.standard.bool(forKey: Self.skipKey)
        }
    }

    // MARK: Correo (código de 6 dígitos)

    /// Dirección a la que vuelve el enlace mágico del correo (debe estar en la lista de Supabase).
    static let redirectURL = "ritmo://auth-callback"

    /// Envía un correo con un enlace (y un código, si la plantilla lo incluye).
    func sendEmailCode(to email: String) async throws {
        let path = "/auth/v1/otp?redirect_to=" + (Self.redirectURL.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
        _ = try await post(path, body: ["email": email, "create_user": true])
    }

    /// ¿Es el enlace de vuelta del correo? (ritmo://auth-callback#access_token=…)
    static func isCallback(_ url: URL) -> Bool { url.scheme == "ritmo" && url.host == "auth-callback" }

    /// Termina el acceso con los datos que trae el enlace mágico.
    func handleCallback(_ url: URL) async throws {
        var items: [String: String] = [:]
        for part in (url.fragment ?? url.query ?? "").split(separator: "&") {
            let kv = part.split(separator: "=", maxSplits: 1).map { String($0).removingPercentEncoding ?? String($0) }
            if kv.count == 2 { items[kv[0]] = kv[1].replacingOccurrences(of: "+", with: " ") }
        }
        if items["error"] != nil || items["error_code"] != nil {
            throw AuthError.server(Self.message(for: ["error_code": items["error_code"] ?? "",
                                                      "msg": items["error_description"] ?? ""], status: 400))
        }
        guard let access = items["access_token"], let refresh = items["refresh_token"] else { throw AuthError.invalidResponse }
        var req = request("/auth/v1/user")
        req.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let user = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw AuthError.invalidResponse }
        try store(["access_token": access, "refresh_token": refresh, "user": user,
                   "expires_in": Double(items["expires_in"] ?? "") ?? 3600], provider: "email")
    }

    func verifyEmailCode(_ code: String, email: String) async throws {
        let json = try await post("/auth/v1/verify", body: ["email": email, "token": code, "type": "email"])
        try store(json, provider: "email")
    }

    // MARK: Apple

    /// `idToken` es el identityToken de ASAuthorizationAppleIDCredential; `nonce`, el valor sin cifrar.
    func signInWithApple(idToken: String, nonce: String) async throws {
        let json = try await post("/auth/v1/token?grant_type=id_token",
                                  body: ["provider": "apple", "id_token": idToken, "nonce": nonce])
        try store(json, provider: "apple")
    }

    // MARK: Sesión

    /// Renueva el token si caduca en menos de 5 minutos. Si el servidor lo rechaza, cierra la sesión.
    func refreshIfNeeded() async {
        guard let account, account.expiresAt.timeIntervalSinceNow < 300 else { return }
        do {
            let json = try await post("/auth/v1/token?grant_type=refresh_token", body: ["refresh_token": account.refreshToken])
            try store(json, provider: account.provider)
        } catch AuthError.server {
            signOut()
        } catch {
            // Sin conexión: se reintenta la próxima vez.
        }
    }

    func signOut() {
        if let token = account?.accessToken {
            var req = request("/auth/v1/logout")
            req.httpMethod = "POST"
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            Task.detached { _ = try? await URLSession.shared.data(for: req) }
        }
        account = nil
        skippedSignIn = false
        Keychain.delete(Self.keychainAccount)
    }

    func continueWithoutAccount() { skippedSignIn = true }

    // MARK: Utilidades

    static func randomNonce(length: Int = 32) -> String {
        let chars = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        return String((0..<length).map { _ in chars[Int.random(in: 0..<chars.count)] })
    }

    static func sha256(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func isValidEmail(_ s: String) -> Bool {
        s.range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]{2,}$"#, options: .regularExpression) != nil
    }

    private func request(_ path: String) -> URLRequest {
        var req = URLRequest(url: URL(string: path, relativeTo: Self.projectURL)!)
        req.setValue(Self.publishableKey, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 20
        return req
    }

    private func post(_ path: String, body: [String: Any]) async throws -> [String: Any] {
        var req = request(path)
        req.httpMethod = "POST"
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse else { throw AuthError.invalidResponse }
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard (200..<300).contains(http.statusCode) else {
            throw AuthError.server(Self.message(for: json, status: http.statusCode))
        }
        return json
    }

    private func store(_ json: [String: Any], provider: String) throws {
        guard let access = json["access_token"] as? String,
              let refresh = json["refresh_token"] as? String,
              let user = json["user"] as? [String: Any],
              let id = user["id"] as? String else { throw AuthError.invalidResponse }
        let expiresIn = (json["expires_in"] as? Double) ?? 3600
        let acc = Account(userID: id, email: user["email"] as? String, provider: provider,
                          accessToken: access, refreshToken: refresh,
                          expiresAt: Date().addingTimeInterval(expiresIn))
        account = acc
        if let data = try? JSONEncoder().encode(acc) { Keychain.write(data, Self.keychainAccount) }
    }

    /// Traduce los errores habituales de Supabase Auth.
    static func message(for json: [String: Any], status: Int) -> String {
        let code = (json["error_code"] as? String) ?? (json["code"] as? String) ?? ""
        let raw = (json["msg"] as? String) ?? (json["error_description"] as? String) ?? (json["message"] as? String) ?? ""
        switch code {
        case "otp_expired": return "El código no es válido o ha caducado. Pide uno nuevo."
        case "over_email_send_rate_limit", "over_request_rate_limit":
            return "Has pedido demasiados códigos. Espera un momento y vuelve a intentarlo."
        case "email_address_invalid", "validation_failed": return "Revisa el correo: no parece válido."
        case "provider_disabled": return "Este método de acceso aún no está activado."
        case "email_address_not_authorized":
            return "Por ahora el servidor de correo solo envía a direcciones autorizadas."
        default:
            if status == 429 { return "Demasiados intentos. Espera un momento." }
            if raw.localizedCaseInsensitiveContains("token") { return "El código no es válido o ha caducado." }
            return raw.isEmpty ? "Algo ha fallado (\(status)). Inténtalo de nuevo." : raw
        }
    }
}

/// Llavero del sistema: guarda la sesión cifrada y solo accesible en este iPhone.
enum Keychain {
    private static let service = "com.ritmo.planner.auth"

    static func write(_ data: Data, _ account: String) {
        delete(account)
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account,
                                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
                                kSecValueData as String: data]
        SecItemAdd(q as CFDictionary, nil)
    }

    static func read(_ account: String) -> Data? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    static func delete(_ account: String) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account]
        SecItemDelete(q as CFDictionary)
    }
}
