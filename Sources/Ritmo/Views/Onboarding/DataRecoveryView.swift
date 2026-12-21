import SwiftUI
import UniformTypeIdentifiers

/// «No se pudieron abrir tus datos» (A4). Se muestra a pantalla completa antes de
/// Inicio y no se cierra deslizando: hasta que eliges, no se escriben copias ni se
/// sube nada a tu cuenta. Restaurar la última copia y descargar desde tu cuenta se
/// ordenan por fecha: la más reciente es la opción principal.
struct DataRecoveryView: View {
    @EnvironmentObject var store: AppStore
    let problem: DataProblem

    private enum Working { case restoring, downloading }

    @State private var latest: BackupEntry?
    @State private var hasCopies = false
    @State private var working: Working?
    @State private var message: String?
    @State private var offline = false
    @State private var picking = false
    @State private var choosingCopy = false
    @State private var confirmFresh = false
    @AccessibilityFocusState private var titleFocused: Bool

    private var signedIn: Bool { store.syncEnvironment?.isSignedIn() ?? false }
    private var lastSync: Date? { store.syncEnvironment?.ledger.lastSync }
    private var accountFirst: Bool { AppStore.accountIsMoreRecent(backup: latest?.date, lastSync: lastSync) }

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
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($titleFocused)
                switch problem {
                case .unreadable:
                    Text(bodyText)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    options
                case .locked:
                    Text(DataTexts.recoveryLockedMessage)
                        .foregroundStyle(Theme.textSecondary)
                    OptionButton(title: DataTexts.recoveryRetry, prominent: true) { store.retryLoadingData() }
                }
                if let message {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Theme.background.ignoresSafeArea())
        .interactiveDismissDisabled()
        .disabled(working != nil)
        .onAppear {
            let copies = store.localBackups()
            hasCopies = !copies.isEmpty
            latest = copies.first { $0.data != nil }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { titleFocused = true }
        }
        .onChange(of: message) { _, text in if let text { announce(text) } }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            restoreFromFile(url)
        }
        .sheet(isPresented: $choosingCopy) {
            BackupListSheet { entry in
                choosingCopy = false
                restore(entry)
            } onPickFile: { url in
                choosingCopy = false
                restoreFromFile(url)
            }
        }
        .confirmationDialog(DataTexts.recoveryStartFreshConfirmTitle, isPresented: $confirmFresh, titleVisibility: .visible) {
            Button(DataTexts.recoveryStartFresh, role: .destructive) { store.resolveDataProblemStartingFresh() }
            Button(DataTexts.cancel, role: .cancel) {}
        } message: {
            Text(signedIn ? DataTexts.recoveryStartFreshConfirmMessage + " " + DataTexts.recoveryStartFreshConfirmSignedIn
                          : DataTexts.recoveryStartFreshConfirmMessage)
        }
    }

    private var bodyText: String {
        if latest == nil && !signedIn { return DataTexts.recoveryBody + " " + DataTexts.recoveryNoCopies }
        return signedIn ? DataTexts.recoveryBodySignedIn : DataTexts.recoveryBody
    }

    @ViewBuilder private var options: some View {
        VStack(alignment: .leading, spacing: 10) {
            let both = latest != nil && signedIn
            if accountFirst {
                accountOption(primary: true, mostRecent: both)
                backupOption(primary: false, mostRecent: false)
            } else {
                backupOption(primary: true, mostRecent: both)
                accountOption(primary: latest == nil, mostRecent: false)
            }
            if latest == nil && !signedIn {
                OptionButton(title: DataTexts.recoveryPickFilePrimary, prominent: true) { picking = true }
            } else {
                Button(DataTexts.recoveryOtherCopy) {
                    if hasCopies { choosingCopy = true } else { picking = true }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.brand)
                .padding(.vertical, 6)
            }
            Button(DataTexts.recoveryStartFresh) { confirmFresh = true }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.danger)
                .padding(.top, 14)
        }
        .padding(.top, 8)
    }

    @ViewBuilder private func backupOption(primary: Bool, mostRecent: Bool) -> some View {
        if let latest, let d = latest.data {
            let counts = (d.events.count, d.habits.count, d.sessions.count)
            OptionButton(title: working == .restoring ? DataTexts.recoveryRestoring : DataTexts.recoveryRestoreLatest,
                         detail: DataTexts.recoveryBackupDetail(date: latest.date, events: counts.0, habits: counts.1, sessions: counts.2),
                         badge: mostRecent ? DataTexts.recoveryMostRecent : nil,
                         prominent: primary, loading: working == .restoring,
                         spoken: DataTexts.recoveryBackupSpoken(date: latest.date, events: counts.0, habits: counts.1,
                                                                sessions: counts.2, mostRecent: mostRecent)) {
                restore(latest)
            }
        }
    }

    @ViewBuilder private func accountOption(primary: Bool, mostRecent: Bool) -> some View {
        if signedIn {
            let title = working == .downloading ? DataTexts.recoveryDownloading
                : (offline ? DataTexts.recoveryRetryDownload : DataTexts.recoveryFromAccount)
            let detail = lastSync.map { DataTexts.recoveryAccountDetail(lastSync: $0) }
            OptionButton(title: title, detail: detail,
                         badge: mostRecent ? DataTexts.recoveryMostRecent : nil,
                         prominent: primary, loading: working == .downloading,
                         spoken: [title, detail, mostRecent ? DataTexts.recoveryMostRecentSpoken : nil]
                            .compactMap { $0 }.joined(separator: ", ")) {
                download()
            }
        }
    }

    private func restore(_ entry: BackupEntry) {
        guard let d = entry.data else {
            message = DataTexts.recoveryCopyFailed
            return
        }
        message = nil
        working = .restoring
        announce(DataTexts.recoveryRestoring)
        Task {
            await Task.yield()
            store.resolveDataProblem(restoring: d, backupDate: entry.date)
            working = nil
        }
    }

    private func restoreFromFile(_ url: URL) {
        let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
        switch store.readBackupResult(at: url) {
        case .ok(let d): restore(BackupEntry(url: url, date: date, data: d))
        case .invalid: message = DataTexts.recoveryCopyFailed
        case .newerVersion: message = DataTexts.backupFromNewerVersion
        }
    }

    private func download() {
        message = nil
        working = .downloading
        announce(DataTexts.recoveryDownloading)
        Task {
            let error = await store.resolveDataProblemFromAccount()
            offline = error == DataTexts.recoveryOffline
            message = error
            working = nil
        }
    }

    private func announce(_ text: String) {
        UIAccessibility.post(notification: .announcement, argument: text)
    }
}

/// Una opción de la hoja: un solo botón para VoiceOver, con título, detalle y etiqueta.
private struct OptionButton: View {
    var title: String
    var detail: String? = nil
    var badge: String? = nil
    var prominent: Bool
    var loading = false
    var spoken: String? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                if let badge {
                    Text(badge)
                        .font(.caption2.weight(.bold).monospaced())
                        .foregroundStyle(prominent ? Theme.background.opacity(0.8) : Theme.textSecondary)
                }
                HStack(spacing: 8) {
                    if loading { ProgressView().tint(prominent ? Theme.background : Theme.textPrimary) }
                    Text(title).font(.body.weight(.semibold))
                }
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(prominent ? Theme.background.opacity(0.8) : Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .foregroundStyle(prominent ? Theme.background : Theme.textPrimary)
            .background(prominent ? Theme.textPrimary : Theme.textPrimary.opacity(0.08),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken ?? title)
        .accessibilityAddTraits(.isButton)
    }
}

/// «Elegir otra copia…»: las copias de Copias y, al final, «Buscar en Archivos…».
private struct BackupListSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var onPick: (BackupEntry) -> Void
    var onPickFile: (URL) -> Void
    @State private var entries: [BackupEntry] = []
    @State private var picking = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(entries) { entry in
                    Button { onPick(entry) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Copia del \(DataTexts.shortDayAtTime(entry.date))")
                                .foregroundStyle(Theme.textPrimary)
                            if let d = entry.data {
                                Text(DataTexts.contents(events: d.events.count, habits: d.habits.count, sessions: d.sessions.count))
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                    .accessibilityLabel(entry.data.map {
                        "Copia del \(DataTexts.longDayAtTime(entry.date)). "
                            + DataTexts.contents(events: $0.events.count, habits: $0.habits.count, sessions: $0.sessions.count, spoken: true)
                    } ?? "Copia del \(DataTexts.longDayAtTime(entry.date))")
                }
                Button(DataTexts.recoveryPickFile) { picking = true }
            }
            .navigationTitle(String(DataTexts.recoveryOtherCopy.dropLast()))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(DataTexts.cancel) { dismiss() } }
            }
        }
        .onAppear { entries = store.localBackups() }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.json]) { result in
            if case .success(let url) = result { onPickFile(url) }
        }
    }
}
