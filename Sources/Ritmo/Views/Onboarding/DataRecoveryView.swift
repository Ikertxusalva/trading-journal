import SwiftUI
import UniformTypeIdentifiers

/// Pantalla de elección cuando tus datos no se pudieron abrir (A4).
/// Se muestra a pantalla completa antes de Inicio y no se cierra deslizando:
/// hasta que eliges, no se escriben copias ni se sube nada a tu cuenta.
struct DataRecoveryView: View {
    @EnvironmentObject var store: AppStore
    let problem: DataProblem

    @State private var latest: (date: String, data: AppData)?
    @State private var working = false
    @State private var message: String?
    @State private var picking = false
    @State private var confirmFresh = false

    private var signedIn: Bool { store.syncEnvironment?.isSignedIn() ?? false }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(Theme.warning)
                    .accessibilityHidden(true)
                Text(DataTexts.recoveryTitle)
                    .font(.title2.bold())
                    .foregroundStyle(Theme.textPrimary)
                switch problem {
                case .unreadable(let url):
                    Text(DataTexts.recoveryMessage(setAsideName: url.lastPathComponent))
                        .foregroundStyle(Theme.textSecondary)
                    options
                case .locked:
                    Text(DataTexts.recoveryLockedMessage)
                        .foregroundStyle(Theme.textSecondary)
                    action(DataTexts.recoveryRetry, icon: "arrow.clockwise", prominent: true) {
                        store.retryLoadingData()
                    }
                }
                if let message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(Theme.danger)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background.ignoresSafeArea())
        .interactiveDismissDisabled()
        .disabled(working)
        .overlay { if working { ProgressView() } }
        .onAppear { latest = store.latestReadableBackup() }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            if let restored = store.readBackup(at: url) {
                store.resolveDataProblem(restoring: restored)
            } else {
                message = DataTexts.recoveryPickFileInvalid
            }
        }
        .confirmationDialog(DataTexts.recoveryStartFreshConfirmTitle, isPresented: $confirmFresh, titleVisibility: .visible) {
            Button(DataTexts.recoveryStartFresh, role: .destructive) { store.resolveDataProblemStartingFresh() }
        } message: {
            Text(signedIn ? DataTexts.recoveryStartFreshConfirmMessageSignedIn : DataTexts.recoveryStartFreshConfirmMessage)
        }
    }

    @ViewBuilder private var options: some View {
        VStack(spacing: 10) {
            if let latest {
                action(DataTexts.recoveryRestoreLatest(latest.date), icon: "clock.arrow.circlepath", prominent: true) {
                    store.resolveDataProblem(restoring: latest.data)
                }
            }
            if signedIn {
                action(DataTexts.recoveryFromAccount, icon: "person.crop.circle.badge.checkmark", prominent: latest == nil) {
                    working = true
                    Task {
                        message = await store.resolveDataProblemFromAccount()
                        working = false
                    }
                }
            }
            action(DataTexts.recoveryPickFile, icon: "folder", prominent: false) { picking = true }
            action(DataTexts.recoveryStartFresh, icon: "sparkles", prominent: false) { confirmFresh = true }
        }
        .padding(.top, 8)
    }

    private func action(_ title: String, icon: String, prominent: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(title, systemImage: icon)
                .font(.body.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 48)
                .foregroundStyle(prominent ? Theme.background : Theme.textPrimary)
                .background(prominent ? Theme.textPrimary : Theme.textPrimary.opacity(0.08),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
