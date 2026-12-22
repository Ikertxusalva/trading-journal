import SwiftUI

/// «Sincronización en pausa»: tu cuenta tiene datos de una versión más nueva de
/// Life OS (A5). «Ahora no» la oculta 24 h; se quita sola al actualizar.
struct SyncPauseCard: View {
    @EnvironmentObject var store: AppStore
    @State private var showHowTo = false

    var body: some View {
        if store.showsSyncPauseCard() {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    IconBadge(systemName: "arrow.triangle.2.circlepath", tint: Theme.warning, size: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        MonoLabel(text: DataTexts.pauseCardLabel)
                        Text(DataTexts.pauseCardTitle)
                            .font(Theme.Font.section)
                            .foregroundStyle(Theme.textPrimary)
                        Text(DataTexts.pauseCardBody)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(DataTexts.pauseCardSpoken)
                HStack(spacing: 10) {
                    Button(DataTexts.pauseHowTo) { showHowTo = true }
                        .buttonStyle(.borderedProminent)
                        .foregroundStyle(Theme.onInverse) // con el tinte claro del modo oscuro, el texto blanco no se leía
                    Button(DataTexts.pauseNotNow) { store.hideSyncPauseCard() }
                        .buttonStyle(.bordered)
                }
                .font(.subheadline.weight(.semibold))
            }
            .card()
            .accessibilityIdentifier("home.syncPause")
            .sheet(isPresented: $showHowTo) { HowToUpdateSheet() }
        }
    }
}

/// Hoja «Cómo actualizar».
struct HowToUpdateSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(DataTexts.howToTitle)
                .font(.title2.bold())
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text(DataTexts.howToMessage)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button { dismiss() } label: {
                Text(DataTexts.ok)
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(Theme.onInverse)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(24)
        .presentationDetents([.medium])
    }
}
