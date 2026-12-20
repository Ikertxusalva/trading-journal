import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmReset = false
    @State private var exportURL: URL?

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
                    Button("Revisar permisos") { NotificationService.openSettings() }
                    Button("Reprogramar todos los avisos") {
                        store.rescheduleAllNotifications()
                        store.show("Avisos reprogramados", icon: "bell.badge.fill")
                    }
                }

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
                    Text("Todo se guarda solo en este iPhone. Life OS no usa cuentas ni servidores.")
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
