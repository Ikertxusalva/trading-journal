import SwiftUI
import UIKit

/// «Elige qué versión conservar»: hay cambios tuyos sin subir y tu cuenta cambió
/// desde otro dispositivo. La sincronización está en pausa en este iPhone hasta que
/// eliges; mientras tanto la app se usa con normalidad. Tarjeta fija (sin «Ahora no»),
/// con el mismo estilo que `SyncPauseCard`. Si a la vez hay que actualizar Life OS,
/// solo se muestra esa tarjeta.
struct SyncConflictCard: View {
    @EnvironmentObject var store: AppStore
    @State private var comparing = false

    var body: some View {
        if store.showsSyncConflictCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    IconBadge(systemName: "arrow.triangle.branch", tint: Theme.warning, size: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        MonoLabel(text: DataTexts.conflictCardLabel)
                        Text(DataTexts.conflictTitle)
                            .font(Theme.Font.section)
                            .foregroundStyle(Theme.textPrimary)
                        Text(DataTexts.conflictCardBody)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                PrimaryButton(title: DataTexts.conflictCompare) { comparing = true }
                    .accessibilityIdentifier("home.syncConflict.compare")
            }
            .card()
            // VoiceOver: un solo elemento que abre la comparación.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(DataTexts.conflictCardSpoken)
            .accessibilityHint(DataTexts.conflictCardHint)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { comparing = true }
            .accessibilityIdentifier("home.syncConflict")
            .sheet(isPresented: $comparing) { SyncConflictSheet() }
        }
    }
}

/// La pregunta: las dos versiones con el mismo peso (ninguna recomendada). Se puede
/// cerrar («Decidir más tarde»); al elegir se confirma y la elección se aplica entera o
/// no se aplica.
struct SyncConflictSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @AccessibilityFocusState private var titleFocused: Bool
    @State private var confirming: SyncConflictChoice?
    @State private var working: SyncConflictChoice?
    @State private var failed: SyncConflictChoice?
    @State private var error: String?
    @State private var shownStamp: String?
    @State private var accountChangedAgain = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if accountChangedAgain {
                    Text(DataTexts.conflictAccountChangedAgain)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("syncConflict.changedAgain")
                }
                Text(DataTexts.conflictTitle)
                    .font(.title2.bold())
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleFocused)
                Text(DataTexts.conflictSheetBody)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let conflict = store.syncState.conflict, let v = store.syncConflictVersions() {
                    let hereWhen = DataTexts.conflictThisDeviceWhen(conflict.localSince)
                    let thereWhen = DataTexts.conflictAccountWhen(device: conflict.remoteDevice, date: conflict.remoteDate,
                                                                  thisDevice: store.syncDeviceName)
                    VersionCard(label: DataTexts.conflictThisDeviceLabel, when: hereWhen,
                                counts: v.thisDevice, other: v.account,
                                button: buttonTitle(.thisDevice, keep: DataTexts.conflictKeepThisDevice),
                                loading: working == .thisDevice, disabled: working != nil,
                                spoken: DataTexts.conflictSpoken(keep: DataTexts.conflictKeepThisDevice, when: hereWhen,
                                                                 events: v.thisDevice.events, habits: v.thisDevice.habits,
                                                                 sessions: v.thisDevice.sessions)) { tap(.thisDevice) }
                        .accessibilityIdentifier("syncConflict.thisDevice")
                    VersionCard(label: DataTexts.conflictAccountLabel, when: thereWhen,
                                counts: v.account, other: v.thisDevice,
                                button: buttonTitle(.account, keep: DataTexts.conflictKeepAccount),
                                loading: working == .account, disabled: working != nil,
                                spoken: DataTexts.conflictSpoken(keep: DataTexts.conflictKeepAccount, when: thereWhen,
                                                                 events: v.account.events, habits: v.account.habits,
                                                                 sessions: v.account.sessions)) { tap(.account) }
                        .accessibilityIdentifier("syncConflict.account")
                }
                if let error {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(Theme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(DataTexts.conflictLater) { dismiss() }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .disabled(working != nil)
                    .accessibilityIdentifier("syncConflict.later")
            }
            .padding(24)
        }
        .presentationDetents([.large])
        .confirmationDialog(confirming == .account ? DataTexts.conflictConfirmAccountTitle
                                                   : DataTexts.conflictConfirmThisDeviceTitle,
                            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
                            titleVisibility: .visible, presenting: confirming) { choice in
            Button(choice == .account ? DataTexts.conflictKeepAccount : DataTexts.conflictKeepThisDevice) { keep(choice) }
            Button(DataTexts.cancelChoice, role: .cancel) {}
        } message: { choice in
            if let conflict = store.syncState.conflict {
                Text(choice == .account
                     ? DataTexts.conflictConfirmAccountMessage(since: conflict.localSince)
                     : DataTexts.conflictConfirmThisDeviceMessage(device: conflict.remoteDevice, date: conflict.remoteDate))
            }
        }
        .onChange(of: store.syncState.conflict?.remoteStamp) { _, stamp in
            guard let stamp, let shown = shownStamp, stamp != shown else { return }
            // Tu cuenta acaba de cambiar otra vez: su tarjeta ya enseña la versión nueva.
            shownStamp = stamp
            accountChangedAgain = true
            failed = nil
            error = nil
            announce(DataTexts.conflictAccountChangedAgain)
        }
        .onChange(of: store.syncState.conflict == nil) { _, gone in
            if gone && working == nil { dismiss() }
        }
        .onChange(of: store.syncState.paused != nil) { _, paused in
            // Hay que actualizar antes de poder comparar: solo queda «Actualiza Life OS».
            if paused { dismiss() }
        }
        .task {
            shownStamp = store.syncState.conflict?.remoteStamp
            titleFocused = true
            // Mientras la hoja está abierta se mira de vez en cuando si tu cuenta volvió a cambiar.
            while !Task.isCancelled {
                if working == nil { await store.syncNow() }
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
    }

    private func buttonTitle(_ choice: SyncConflictChoice, keep: String) -> String {
        if working == choice { return choice == .thisDevice ? DataTexts.conflictUploading : DataTexts.conflictDownloading }
        if failed == choice { return DataTexts.conflictRetry }
        return keep
    }

    private func tap(_ choice: SyncConflictChoice) {
        // «Reintentar» repite la elección ya confirmada.
        if failed == choice { keep(choice) } else { confirming = choice }
    }

    private func keep(_ choice: SyncConflictChoice) {
        working = choice
        failed = nil
        error = nil
        Task {
            let result = await store.resolveSyncConflict(keeping: choice)
            working = nil
            switch result {
            case .done:
                announce(choice == .thisDevice ? DataTexts.conflictKeptThisDevice : DataTexts.conflictKeptAccount)
                dismiss()
            case .accountChanged:
                break // lo cuenta el aviso naranja de arriba
            case .failed(let message):
                failed = choice
                error = message
                announce(message)
            }
        }
    }

    private func announce(_ text: String) {
        UIAccessibility.post(notification: .announcement, argument: text)
    }
}

/// Una versión: de dónde y cuándo, qué tiene (en negrita lo que difiere de la otra) y su botón.
/// Para VoiceOver es un solo botón.
private struct VersionCard: View {
    let label: String
    let when: String
    let counts: SyncVersionSummary
    let other: SyncVersionSummary
    let button: String
    let loading: Bool
    let disabled: Bool
    let spoken: String
    let action: () -> Void

    private var countsText: AttributedString {
        let mine = DataTexts.contentItems(events: counts.events, habits: counts.habits, sessions: counts.sessions)
        let theirs = DataTexts.contentItems(events: other.events, habits: other.habits, sessions: other.sessions)
        var out = AttributedString()
        for (i, item) in mine.enumerated() {
            var number = AttributedString("\(item.0)")
            if item.0 != theirs[i].0 { number.inlinePresentationIntent = .stronglyEmphasized }
            out += number
            out += AttributedString(" \(item.1)" + (i < mine.count - 1 ? ", " : ""))
        }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            MonoLabel(text: label)
            Text(when)
                .font(.subheadline)
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(countsText)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
            Button(action: action) {
                HStack(spacing: 8) {
                    if loading { ProgressView() }
                    Text(button)
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .disabled(disabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(loading ? button : spoken)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if !disabled { action() } }
    }
}
