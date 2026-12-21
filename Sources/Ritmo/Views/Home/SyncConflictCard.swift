import SwiftUI

/// «Elige qué versión conservar»: hay cambios tuyos sin subir y tu cuenta cambió
/// desde otro dispositivo. La sincronización está en pausa en este iPhone hasta que
/// eliges; mientras tanto la app se puede usar con normalidad.
struct SyncConflictCard: View {
    @EnvironmentObject var store: AppStore
    @State private var choosing = false

    var body: some View {
        if store.showsSyncConflictCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    IconBadge(systemName: "arrow.triangle.branch", tint: Theme.warning, size: 34)
                    VStack(alignment: .leading, spacing: 3) {
                        MonoLabel(text: DataTexts.conflictCardLabel)
                        Text(DataTexts.conflictCardTitle)
                            .font(Theme.Font.section)
                            .foregroundStyle(Theme.textPrimary)
                        Text(DataTexts.conflictCardBody)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(DataTexts.conflictCardSpoken)
                PrimaryButton(title: DataTexts.conflictChoose) { choosing = true }
                    .accessibilityIdentifier("home.syncConflict.choose")
            }
            .card()
            .accessibilityIdentifier("home.syncConflict")
            .sheet(isPresented: $choosing) { SyncConflictSheet() }
        }
    }
}

/// La pregunta: las dos versiones, con fecha y lo que tiene cada una.
struct SyncConflictSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirming: SyncConflictChoice?
    @State private var working: SyncConflictChoice?
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(DataTexts.conflictSheetTitle)
                    .font(.title2.bold())
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(DataTexts.conflictSheetBody)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let versions = store.syncConflictVersions() {
                    OptionButton(title: DataTexts.conflictThisDevice,
                                 detail: DataTexts.conflictThisDeviceDetail(versions.thisDevice),
                                 prominent: false, loading: working == .thisDevice,
                                 spoken: DataTexts.conflictThisDeviceSpoken(versions.thisDevice)) {
                        confirming = .thisDevice
                    }
                    .accessibilityIdentifier("syncConflict.thisDevice")
                    OptionButton(title: DataTexts.conflictAccount,
                                 detail: DataTexts.conflictAccountDetail(versions.account),
                                 prominent: false, loading: working == .account,
                                 spoken: DataTexts.conflictAccountSpoken(versions.account)) {
                        confirming = .account
                    }
                    .accessibilityIdentifier("syncConflict.account")
                }
                if let error {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(Theme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(DataTexts.conflictNotNow) { dismiss() }
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .padding(24)
            .disabled(working != nil)
        }
        .presentationDetents([.large])
        .confirmationDialog(confirming == .account ? DataTexts.conflictConfirmAccountTitle
                                                   : DataTexts.conflictConfirmThisDeviceTitle,
                            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
                            titleVisibility: .visible, presenting: confirming) { choice in
            Button(DataTexts.conflictKeep) { keep(choice) }
            Button(DataTexts.cancel, role: .cancel) {}
        } message: { choice in
            Text(choice == .account ? DataTexts.conflictConfirmAccountMessage : DataTexts.conflictConfirmThisDeviceMessage)
        }
        .onChange(of: store.syncState.conflict) { _, conflict in
            if conflict == nil && working == nil { dismiss() }
        }
    }

    private func keep(_ choice: SyncConflictChoice) {
        working = choice
        error = nil
        Task {
            let failure = await store.resolveSyncConflict(keeping: choice)
            working = nil
            if let failure { error = failure } else { dismiss() }
        }
    }
}
