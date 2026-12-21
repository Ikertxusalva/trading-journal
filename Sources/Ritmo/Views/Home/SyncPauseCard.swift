import SwiftUI

/// «Sincronización en pausa»: tu cuenta tiene datos de una versión más nueva de
/// Life OS (A5). «Ahora no» la oculta 24 h; se quita sola al actualizar.
struct SyncPauseCard: View {
    @EnvironmentObject var store: AppStore
    @State private var showHowTo = false

    var body: some View {
        if store.showsSyncPauseCard(), let pause = store.syncState.paused {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    IconBadge(systemName: "arrow.triangle.2.circlepath", tint: Theme.warning, size: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        MonoLabel(text: DataTexts.pauseCardLabel)
                        Text(DataTexts.pauseCardTitle)
                            .font(Theme.Font.section)
                            .foregroundStyle(Theme.textPrimary)
                        Text(DataTexts.updateMessage(remoteApp: pause.remoteApp, localApp: AppStore.appVersion))
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 10) {
                    Button(DataTexts.pauseHowTo) { showHowTo = true }
                        .buttonStyle(.borderedProminent)
                    Button(DataTexts.pauseNotNow) { store.hideSyncPauseCard() }
                        .buttonStyle(.bordered)
                }
                .font(.subheadline.weight(.semibold))
            }
            .card()
            .accessibilityIdentifier("home.syncPause")
            .alert(DataTexts.pauseHowTo, isPresented: $showHowTo) {
                Button(DataTexts.ok, role: .cancel) {}
            } message: {
                Text(DataTexts.pauseHowToMessage)
            }
        }
    }
}
