import SwiftUI
import AuthenticationServices

/// Arranque de la app: icono animado → acceso (si hace falta) → la app.
struct LaunchFlowView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var auth = AuthService.shared
    @State private var showSplash = !RitmoApp.isUITesting

    var body: some View {
        ZStack {
            if auth.needsSignIn && !showSplash {
                SignInView()
                    .transition(.opacity)
            } else if !showSplash {
                RootView()
                    .transition(.opacity)
            }
            if showSplash {
                SplashView()
                    .transition(.opacity.combined(with: .scale(scale: 1.08)))
                    .zIndex(1)
            }
        }
        .animation(.easeInOut(duration: 0.45), value: showSplash)
        .animation(.easeInOut(duration: 0.35), value: auth.needsSignIn)
        // Tus datos no se pudieron abrir: eliges qué hacer antes de ver Inicio.
        .fullScreenCover(isPresented: Binding(get: { store.dataProblem != nil && !showSplash }, set: { _ in })) {
            if let problem = store.dataProblem {
                DataRecoveryView(problem: problem)
                    .environmentObject(store)
            }
        }
        // Al iniciar sesión, trae (o sube) tus datos de la cuenta.
        .onChange(of: auth.account?.userID) { _, user in
            if user != nil { Task { await store.syncNow() } }
        }
        .onOpenURL { url in
            guard AuthService.isCallback(url) else { return }
            Task {
                do { try await auth.handleCallback(url) } catch { auth.lastError = error.localizedDescription }
            }
        }
        .task {
            guard showSplash else { return }
            async let refresh: Void = auth.refreshIfNeeded()
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            await refresh
            showSplash = false
            store.showPendingDataNotice()
        }
    }
}

// MARK: - Icono

/// El icono de Life OS dibujado en SwiftUI: anillo verde con punto blanco.
/// `progress` anima el trazo del anillo (0…1; el icono real lo muestra al 0,8).
struct AppLogo: View {
    var size: CGFloat = 120
    var progress: CGFloat = 0.8

    private let green = Color(red: 0x57 / 255, green: 0xBC / 255, blue: 0x8A / 255)

    var body: some View {
        let line = size * 0.085
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                .fill(Color(white: 0.04))
            RadialGradient(colors: [green.opacity(0.22), .clear], center: .center, startRadius: 0, endRadius: size * 0.25)
            Circle()
                .stroke(Color(white: 0.15), lineWidth: line)
                .frame(width: size * 0.5, height: size * 0.5)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(green, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: size * 0.5, height: size * 0.5)
            Circle()
                .fill(Color(white: 0.95))
                .frame(width: size * 0.11, height: size * 0.11)
        }
        .frame(width: size, height: size)
        .shadow(color: green.opacity(0.25), radius: size * 0.18, y: size * 0.05)
        .accessibilityHidden(true)
    }
}

/// Pantalla de bienvenida: el icono aparece y el anillo se dibuja.
struct SplashView: View {
    @State private var progress: CGFloat = 0
    @State private var appeared = false

    var body: some View {
        ZStack {
            Color(white: 0.04).ignoresSafeArea()
            VStack(spacing: 22) {
                AppLogo(size: 128, progress: progress)
                    .scaleEffect(appeared ? 1 : 0.86)
                    .opacity(appeared ? 1 : 0)
                Text("Life OS")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(.white)
                    .opacity(appeared ? 1 : 0)
                    .offset(y: appeared ? 0 : 8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Life OS")
        .accessibilityIdentifier("splash")
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.8)) { appeared = true }
            withAnimation(.easeInOut(duration: 1.1).delay(0.15)) { progress = 0.8 }
        }
    }
}

// MARK: - Acceso

struct SignInView: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var auth = AuthService.shared
    @Environment(\.colorScheme) private var scheme

    private enum Step { case start, code }
    @State private var step: Step = .start
    @State private var email = ""
    @State private var code = ""
    @State private var busy = false
    @State private var error: String?
    @State private var nonce = ""
    @State private var resendIn = 0
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ConcentricBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    AppLogo(size: 72)
                        .padding(.top, 56)
                    switch step {
                    case .start: startStep
                    case .code: codeStep
                    }
                    if let error = error ?? auth.lastError {
                        Label(error, systemImage: "exclamationmark.circle.fill")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.red)
                            .transition(.opacity)
                            .accessibilityIdentifier("signin.error")
                    }
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 30)
                .animation(.snappy, value: step)
                .animation(.snappy, value: error)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .disabled(busy)
        .overlay { if busy { ProgressView().controlSize(.large) } }
    }

    // Paso 1: Apple o correo.
    private var startStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Bienvenido a Life OS")
                    .font(.system(size: 34, weight: .bold))
                Text("Crea tu cuenta o entra con la que ya tienes. Tus datos siguen guardados en tu iPhone.")
                    .foregroundStyle(Theme.textSecondary)
            }

            SignInWithAppleButton(.continue) { request in
                nonce = AuthService.randomNonce()
                request.requestedScopes = [.fullName, .email]
                request.nonce = AuthService.sha256(nonce)
            } onCompletion: { result in
                handleApple(result)
            }
            .signInWithAppleButtonStyle(scheme == .dark ? .white : .black)
            .frame(height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityIdentifier("signin.apple")

            HStack {
                Rectangle().fill(Theme.stroke).frame(height: 1)
                Text("o con tu correo").font(.caption).foregroundStyle(Theme.textTertiary).fixedSize()
                Rectangle().fill(Theme.stroke).frame(height: 1)
            }

            TextField("tu@correo.com", text: $email)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focused)
                .submitLabel(.continue)
                .onSubmit(sendCode)
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.stroke))
                .accessibilityIdentifier("signin.email")

            PrimaryButton(title: "Continuar con correo", systemImage: "envelope.fill", action: sendCode)
                .opacity(AuthService.isValidEmail(trimmedEmail) ? 1 : 0.45)
                .accessibilityIdentifier("signin.emailContinue")

            Text("Te enviaremos un código de 6 dígitos. Sin contraseñas.")
                .font(.caption).foregroundStyle(Theme.textTertiary)

            Button("Continuar sin cuenta") { auth.continueWithoutAccount() }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
                .accessibilityIdentifier("signin.skip")
        }
    }

    // Paso 2: el código del correo.
    private var codeStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Revisa tu correo")
                    .font(.system(size: 34, weight: .bold))
                Text("Hemos enviado un código a **\(trimmedEmail)**. Escribe aquí el código de 6 dígitos.")
                    .foregroundStyle(Theme.textSecondary)
            }

            TextField("000000", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .font(.system(size: 34, weight: .semibold, design: .monospaced))
                .multilineTextAlignment(.center)
                .focused($focused)
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.stroke))
                .onChange(of: code) { _, new in
                    let digits = String(new.filter(\.isNumber).prefix(6))
                    if digits != new { code = digits }
                    if digits.count == 6 { verify() }
                }
                .accessibilityIdentifier("signin.code")

            PrimaryButton(title: "Entrar", systemImage: "arrow.right", action: verify)
                .opacity(code.count == 6 ? 1 : 0.45)

            HStack {
                Button("Cambiar correo") {
                    step = .start; code = ""; error = nil
                }
                Spacer()
                Button(resendIn > 0 ? "Reenviar en \(resendIn) s" : "Reenviar código") { sendCode() }
                    .disabled(resendIn > 0)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)
        }
        .onAppear { focused = true }
    }

    private var trimmedEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    // MARK: Acciones

    private func sendCode() {
        let address = trimmedEmail
        guard AuthService.isValidEmail(address) else {
            error = "Escribe un correo válido."
            return
        }
        run {
            try await auth.sendEmailCode(to: address)
            step = .code
            startResendCountdown()
        }
    }

    private func verify() {
        guard code.count == 6 else { return }
        run {
            do {
                try await auth.verifyEmailCode(code, email: trimmedEmail)
            } catch {
                code = ""
                throw error
            }
        }
    }

    private func handleApple(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let err):
            let code = (err as? ASAuthorizationError)?.code
            if code == .canceled { return }
            error = code == .unknown
                ? "No se pudo usar tu cuenta de Apple. Comprueba que has iniciado sesión en Ajustes del iPhone, o entra con tu correo."
                : "No se pudo iniciar sesión con Apple. Inténtalo de nuevo o entra con tu correo."
        case .success(let authorization):
            guard let cred = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = cred.identityToken,
                  let token = String(data: tokenData, encoding: .utf8) else {
                error = "Apple no devolvió los datos de acceso."
                return
            }
            // Apple solo envía el nombre la primera vez.
            if let name = cred.fullName?.givenName, !name.isEmpty, store.data.userName.isEmpty {
                store.data.userName = name
            }
            let raw = nonce
            run { try await auth.signInWithApple(idToken: token, nonce: raw) }
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        error = nil
        auth.lastError = nil
        busy = true
        Task {
            do { try await work() } catch { self.error = error.localizedDescription }
            busy = false
        }
    }

    private func startResendCountdown() {
        resendIn = 60
        Task {
            while resendIn > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                resendIn -= 1
            }
        }
    }
}
