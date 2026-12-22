import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false
    @State private var exportURL: URL?

    /// Explica cuándo llega el aviso para irte a dormir.
    private var bedtimeCaption: String {
        guard store.data.bedtimeReminder else { return "Desactivado" }
        guard let t = store.bedtimeReminderTime() else {
            return "Se activa cuando Salud tenga 3 noches con tu hora de acostarte"
        }
        return String(format: "Cada día a las %d:%02d, 30 min antes de tu hora habitual", t.hour, t.minute)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        Text(store.data.userName.isEmpty ? "R" : String(store.data.userName.prefix(1)).uppercased())
                            .font(.system(.title2).weight(.bold))
                            .foregroundStyle(Theme.onInverse)
                            .frame(width: 52, height: 52)
                            .background(Circle().fill(Theme.accent))
                        TextField("Tu nombre", text: $store.data.userName)
                            .font(Theme.Font.headline)
                    }
                    .padding(.vertical, 4)
                }

                AccountSection()
                DeviceCalendarSection()

                Section("Apariencia") {
                    Picker("Tema", selection: $store.data.appearance) {
                        ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Toggle("Vibraciones", isOn: $store.data.hapticsEnabled)
                }

                Section("Objetivos diarios") {
                    Stepper("Agua: \(store.data.waterGoal) vasos", value: $store.data.waterGoal, in: 1...20)
                    Stepper("Foco: \(store.data.focusGoal) min", value: $store.data.focusGoal, in: 10...480, step: 10)
                }

                Section {
                    Picker("Incremento de peso", selection: $store.data.weightIncrement) {
                        ForEach([1.0, 1.25, 2.5, 5.0], id: \.self) { Text("\($0.clean) kg").tag($0) }
                    }
                } header: {
                    Text("Entreno")
                } footer: {
                    Text("Si completas todas las series de un ejercicio, la próxima vez te propondremos este aumento.")
                }

                Section {
                    NavigationLink {
                        DiagnosticsView()
                    } label: {
                        Label("Diagnóstico", systemImage: "stethoscope")
                    }
                    .accessibilityIdentifier("settings.diagnostics")
                } footer: {
                    Text("Comprueba que todo funciona en este iPhone: pruebas automáticas, permisos y una lista para probar a mano.")
                }

                Section("Notificaciones") {
                    Toggle("Recordar la revisión semanal", isOn: Binding(
                        get: { store.data.weeklyReviewReminder },
                        set: { on in
                            store.data.weeklyReviewReminder = on
                            if on { NotificationService.requestAuthorizationIfNeeded() }
                            store.scheduleWeeklyReviewReminder()
                        }))
                        .accessibilityIdentifier("settings.weeklyReminder")
                    Toggle(isOn: Binding(
                        get: { store.data.bedtimeReminder },
                        set: { on in
                            store.data.bedtimeReminder = on
                            if on { NotificationService.requestAuthorizationIfNeeded() }
                            store.scheduleBedtimeReminder()
                        })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Aviso para irte a dormir")
                            Text(bedtimeCaption).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("settings.bedtimeReminder")
                    Button("Revisar permisos") { NotificationService.openSettings() }
                    Button("Reprogramar todos los avisos") {
                        store.rescheduleAllNotifications()
                        store.show("Avisos reprogramados", icon: "bell.badge.fill")
                    }
                }

                BackupSection()

                Section {
                    if let url = exportURL {
                        ShareLink(item: url) { Label("Compartir copia de seguridad", systemImage: "square.and.arrow.up") }
                    } else {
                        Button { exportURL = store.exportURL() } label: {
                            Label("Exportar mis datos (JSON)", systemImage: "arrow.down.doc")
                        }
                    }
                    Button("Volver a ver la bienvenida") {
                        store.data.onboarded = false
                        dismiss()
                    }
                    Button("Borrar todos los datos", role: .destructive) { confirmReset = true }
                } header: {
                    Text("Datos")
                } footer: {
                    Text("Tus datos están en este iPhone y en la carpeta de copias que elijas; la cuenta solo sirve para identificarte.")
                }

                Section {
                    LabeledContent("Versión", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "3.0")
                    LabeledContent("Entrenamiento", value: "Inspirado en openGym")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Hecho") { dismiss() } } }
            .confirmationDialog("¿Borrar todo?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Borrar todos los datos", role: .destructive) {
                    store.resetAll()
                    dismiss()
                }
            } message: {
                Text("Se eliminarán eventos, recordatorios, hábitos, rutinas, retos y entrenos. No se puede deshacer.")
            }
        }
    }
}

/// Copia automática en una carpeta (iCloud Drive) y restauración desde una copia.
struct BackupSection: View {
    @EnvironmentObject var store: AppStore
    @AppStorage(Backup.Key.folderName) private var folderName = ""
    @AppStorage(Backup.Key.lastFolderBackup) private var lastBackup: Double = 0
    @AppStorage(Backup.Key.lastError) private var lastError = ""

    private enum Picking { case folder, restore }
    /// El modo va aparte de `showPicker`: al cerrarse el selector, SwiftUI pone el binding
    /// a false antes de llamar a onCompletion, y entonces ya no sabríamos qué se eligió.
    @State private var pickMode: Picking = .folder
    @State private var showPicker = false
    @State private var pendingRestore: AppData?
    @State private var invalidFile = false
    @State private var newerFile = false

    var body: some View {
        Section {
            if folderName.isEmpty {
                Button { pick(.folder) } label: {
                    Label("Elegir carpeta en iCloud Drive", systemImage: "icloud.and.arrow.up")
                }
                .accessibilityIdentifier("backup.chooseFolder")
            } else {
                LabeledContent {
                    Text(lastBackup > 0 ? Date(timeIntervalSince1970: lastBackup).formatted(.relative(presentation: .named)) : "Aún no")
                } label: {
                    Label(folderName, systemImage: "folder")
                }
                if !lastError.isEmpty {
                    Label(lastError, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
                Button {
                    let ok = store.backUpNow()
                    store.show(ok ? "Copia guardada en «\(folderName)»" : "No se pudo guardar la copia",
                               icon: ok ? "checkmark.icloud.fill" : "exclamationmark.icloud.fill")
                } label: {
                    Label("Hacer copia ahora", systemImage: "arrow.clockwise.icloud")
                }
                Button { pick(.folder) } label: {
                    Label("Cambiar de carpeta", systemImage: "folder.badge.gearshape")
                }
                Button("Dejar de copiar en esta carpeta", role: .destructive) { store.clearBackupFolder() }
            }
            Button { pick(.restore) } label: {
                Label("Restaurar desde una copia…", systemImage: "clock.arrow.circlepath")
            }
        } header: {
            Text("Copia de seguridad")
        } footer: {
            Text("Cada vez que sales de Life OS se guarda una copia en la carpeta elegida (la más reciente y una por día, hasta 14). "
                 + "Elige una carpeta de iCloud Drive y tus datos sobrevivirán aunque borres la app o cambies de iPhone. "
                 + "Además se guardan 7 copias en Archivos → En mi iPhone → Life OS → Copias.")
        }
        .fileImporter(isPresented: $showPicker,
                      allowedContentTypes: pickMode == .folder ? [.folder] : [.json]) { result in
            guard case .success(let url) = result else { return }
            switch pickMode {
            case .folder:
                let ok = store.setBackupFolder(url)
                store.show(ok ? "Copias en «\(url.lastPathComponent)»" : "No se pudo usar esa carpeta",
                           icon: ok ? "checkmark.icloud.fill" : "exclamationmark.icloud.fill")
            case .restore:
                switch store.readBackupResult(at: url) {
                case .ok(let restored): pendingRestore = restored
                case .invalid: invalidFile = true
                case .newerVersion: newerFile = true
                }
            }
        }
        .confirmationDialog("¿Restaurar esta copia?",
                            isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
                            titleVisibility: .visible) {
            Button("Restaurar") {
                if let restored = pendingRestore { store.restore(restored) }
                pendingRestore = nil
            }
        } message: {
            if let d = pendingRestore {
                Text("Sustituirá tus datos actuales por los de la copia (\(d.events.count) eventos, \(d.habits.count) hábitos, "
                     + "\(d.sessions.count) entrenos). Tus datos actuales se guardan antes en Copias y puedes deshacerlo.")
            }
        }
        .alert("Ese archivo no es una copia de Life OS", isPresented: $invalidFile) {
            Button("Vale", role: .cancel) {}
        }
        .alert(DataTexts.pauseCardTitle, isPresented: $newerFile) {
            Button(DataTexts.ok, role: .cancel) {}
        } message: {
            Text(DataTexts.backupFromNewerVersion)
        }
    }

    private func pick(_ mode: Picking) {
        pickMode = mode
        showPicker = true
    }
}

/// Cuenta de Life OS: con qué has entrado y cerrar sesión.
struct AccountSection: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var auth = AuthService.shared
    @State private var confirmSignOut = false
    @State private var showPausedAlert = false
    @State private var showHowTo = false
    @State private var showConflict = false
    @State private var showConflictAlert = false

    private var syncStatus: String {
        if store.syncState.running { return "Sincronizando…" }
        if store.syncState.paused != nil { return DataTexts.pauseSettingsStatus }
        if store.syncState.conflict != nil { return DataTexts.conflictSettingsStatus }
        if let e = store.syncState.error { return e }
        guard let d = store.lastSyncDate else { return "Aún no se ha sincronizado" }
        return "Sincronizado " + d.formatted(.relative(presentation: .named))
    }

    var body: some View {
        Section {
            if let account = auth.account {
                LabeledContent("Sesión iniciada", value: account.email ?? (account.provider == "apple" ? "Apple" : "Cuenta"))
                LabeledContent("Método", value: account.provider == "apple" ? "Apple" : "Correo")
                Toggle("Sincronizar mis datos", isOn: Binding(get: { store.syncEnabled }, set: { store.syncEnabled = $0 }))
                    .accessibilityIdentifier("settings.sync")
                if store.syncEnabled {
                    HStack {
                        Text(syncStatus)
                            .font(.footnote)
                            .foregroundStyle(store.syncState.error == nil && store.syncState.paused == nil
                                             && store.syncState.conflict == nil ? Theme.textSecondary : Theme.warning)
                        Spacer()
                        if store.syncState.paused != nil {
                            Button(DataTexts.pauseHowTo) { showHowTo = true }
                        } else if store.syncState.conflict != nil {
                            Button(DataTexts.conflictCompare) { showConflict = true }
                                .accessibilityIdentifier("settings.syncConflict")
                        } else {
                            Button("Sincronizar ahora") {
                                Task {
                                    let hadConflict = store.syncState.conflict != nil
                                    await store.syncNow()
                                    if store.syncState.paused != nil {
                                        showPausedAlert = true
                                    } else if !hadConflict && store.syncState.conflict != nil {
                                        // Solo si el conflicto se detecta al pulsar «Sincronizar ahora».
                                        showConflictAlert = true
                                    }
                                }
                            }
                            .disabled(store.syncState.running)
                        }
                    }
                }
                Button("Cerrar sesión", role: .destructive) { confirmSignOut = true }
                    .confirmationDialog("¿Cerrar sesión?", isPresented: $confirmSignOut, titleVisibility: .visible) {
                        Button("Cerrar sesión", role: .destructive) {
                            auth.signOut()
                            store.resetSync()
                        }
                    } message: {
                        Text("Tus datos se quedan en este iPhone.")
                    }
            } else {
                Button {
                    auth.signOut() // vuelve a mostrar la pantalla de acceso
                } label: {
                    Label("Iniciar sesión o crear cuenta", systemImage: "person.crop.circle.badge.plus")
                }
            }
        } header: {
            Text("Cuenta")
        } footer: {
            Text(auth.isSignedIn ? "Con la sincronización, tus hábitos, entrenos y agenda se guardan en tu cuenta y llegan a tus otros dispositivos. Salud y Tiempo de uso se quedan en cada dispositivo."
                                 : "Entra con Apple o con tu correo para tener tu cuenta de Life OS.")
        }
        .alert(DataTexts.pauseAlertTitle, isPresented: $showPausedAlert) {
            Button(DataTexts.pauseHowTo) { showHowTo = true }
            Button(DataTexts.ok, role: .cancel) {}
        } message: {
            Text(DataTexts.pauseAlertMessage)
        }
        .sheet(isPresented: $showHowTo) { HowToUpdateSheet() }
        .alert(DataTexts.conflictAlertTitle, isPresented: $showConflictAlert) {
            Button(DataTexts.conflictCompare) { showConflict = true }
            Button(DataTexts.conflictAlertLater, role: .cancel) {}
        } message: {
            Text(DataTexts.conflictAlertMessage)
        }
        .sheet(isPresented: $showConflict) { SyncConflictSheet() }
    }
}

/// Calendario y Recordatorios del iPhone: sincronización en los dos sentidos.
struct DeviceCalendarSection: View {
    @EnvironmentObject var store: AppStore
    @State private var error: String?

    private var status: String {
        let s = store.deviceSyncState
        if s.running { return "Sincronizando…" }
        if let m = s.message { return m }
        guard let d = store.lastDeviceSync else { return "Aún no se ha sincronizado" }
        var parts: [String] = []
        if store.syncDeviceEvents { parts.append("\(s.events) eventos") }
        if store.syncDeviceReminders { parts.append("\(s.reminders) recordatorios") }
        let counts = s.lastSync == nil || parts.isEmpty ? "" : " · " + parts.joined(separator: ", ")
        return "Sincronizado " + d.formatted(.relative(presentation: .named)) + counts
    }

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { store.syncDeviceEvents }, set: { on in
                Task { error = await store.setDeviceSync(events: on) }
            })) {
                Label("Calendario", systemImage: "calendar")
            }
            .accessibilityIdentifier("settings.deviceEvents")
            Toggle(isOn: Binding(get: { store.syncDeviceReminders }, set: { on in
                Task { error = await store.setDeviceSync(reminders: on) }
            })) {
                Label("Recordatorios", systemImage: "checklist")
            }
            .accessibilityIdentifier("settings.deviceReminders")
            if let error {
                Text(error).font(.footnote).foregroundStyle(Theme.warning)
            } else if store.syncDeviceEvents || store.syncDeviceReminders {
                HStack {
                    Text(status)
                        .font(.footnote)
                        .foregroundStyle(store.deviceSyncState.message == nil ? Theme.textSecondary : Theme.warning)
                    Spacer()
                    Button("Sincronizar ahora") { Task { await store.syncDeviceNow() } }
                        .disabled(store.deviceSyncState.running)
                }
            }
        } header: {
            Text("iPhone")
        } footer: {
            Text("Lo que crees, cambies, completes o borres aquí también cambia en el Calendario y Recordatorios del iPhone, y al revés. Eventos desde hace 2 meses hasta dentro de un año. Los avisos los da el iPhone.")
        }
    }
}
