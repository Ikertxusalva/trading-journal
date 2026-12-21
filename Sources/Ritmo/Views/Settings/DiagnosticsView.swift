import SwiftUI

/// Ajustes → Diagnóstico: comprueba en tu propio iPhone que todo funciona.
///  1. Pruebas automáticas de la lógica (sin tocar tus datos).
///  2. Estado del iPhone: permisos, datos guardados, Salud.
///  3. Pruebas en vivo: notificación, vibración, Salud.
///  4. Lista de comprobación para probar a mano cada pantalla.
struct DiagnosticsView: View {
    @EnvironmentObject var store: AppStore
    @State private var logic: [DiagnosticCheck] = []
    @State private var system: [DiagnosticCheck] = []
    @State private var elapsed: Double = 0
    @State private var running = true
    @State private var liveMessage: String?
    @AppStorage("manualChecklist") private var checkedRaw = ""

    private var failures: [DiagnosticCheck] { logic.filter { !$0.passed } }

    var body: some View {
        List {
            Section { summary }

            if !system.isEmpty {
                Section {
                    ForEach(system) { CheckRow(check: $0) }
                } header: {
                    Text("Este iPhone")
                }
            }

            Section {
                Button {
                    NotificationService.requestAuthorizationIfNeeded()
                    NotificationService.sendTest(after: 5)
                    liveMessage = "Notificación programada: sal de la app y espera 5 segundos."
                } label: {
                    Label("Enviar una notificación de prueba", systemImage: "bell.badge")
                }
                Button {
                    haptic(.success)
                    liveMessage = "¿Has notado la vibración? Si no, revisa Ajustes → Vibraciones."
                } label: {
                    Label("Probar la vibración", systemImage: "iphone.radiowaves.left.and.right")
                }
                Button {
                    Task {
                        let error = await store.connectHealth()
                        liveMessage = error ?? "Salud conectada: \(store.data.health?.days.count ?? 0) días leídos."
                        system = await Diagnostics.systemStatus(store: store)
                    }
                } label: {
                    Label("Conectar y leer la app Salud", systemImage: "heart.text.square")
                }
                if let liveMessage {
                    Text(liveMessage)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityIdentifier("diagnostics.liveMessage")
                }
            } header: {
                Text("Pruebas en vivo")
            } footer: {
                Text("Estas sí usan el iPhone de verdad: permisos, avisos y Salud.")
            }

            ForEach(Diagnostics.logicSections, id: \.self) { section in
                let checks = logic.filter { $0.section == section }
                if !checks.isEmpty {
                    Section {
                        SectionChecks(checks: checks)
                    } header: {
                        HStack {
                            Text(section)
                            Spacer()
                            Text("\(checks.filter(\.passed).count)/\(checks.count)")
                                .monospacedDigit()
                        }
                    }
                }
            }

            Section {
                let done = checked
                ForEach(ManualCheck.all) { item in
                    Button {
                        toggle(item)
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: done.contains(item.id) ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(done.contains(item.id) ? Theme.positive : Theme.textTertiary)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title).foregroundStyle(Theme.textPrimary)
                                Text(item.how).font(.footnote).foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                    .accessibilityAddTraits(done.contains(item.id) ? .isSelected : [])
                }
                if !done.isEmpty {
                    Button("Empezar la lista de nuevo", role: .destructive) { checkedRaw = "" }
                }
            } header: {
                HStack {
                    Text("Comprobación a mano")
                    Spacer()
                    Text("\(checked.count)/\(ManualCheck.all.count)").monospacedDigit()
                }
            } footer: {
                Text("Recorre la app siguiendo cada paso y márcalo cuando lo veas funcionar. La lista se guarda.")
            }
        }
        .navigationTitle("Diagnóstico")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    Task { await run() }
                } label: {
                    Label("Volver a comprobar", systemImage: "arrow.clockwise")
                }
                .disabled(running)
                .accessibilityIdentifier("diagnostics.run")
            }
        }
        .task { await run() }
        .refreshable { await run() }
    }

    private var summary: some View {
        let total = logic.count, ok = total - failures.count
        let allGood = total > 0 && failures.isEmpty
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Image(systemName: running ? "hourglass" : (allGood ? "checkmark.seal.fill" : "exclamationmark.triangle.fill"))
                    .font(.system(size: 34))
                    .foregroundStyle(running ? Theme.textSecondary : (allGood ? Theme.positive : Theme.danger))
                    .frame(width: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(running ? "Comprobando…" : (allGood ? "Todo funciona" : "\(failures.count) \(failures.count == 1 ? "prueba falla" : "pruebas fallan")"))
                        .font(.title3.weight(.semibold))
                        .accessibilityIdentifier("diagnostics.result")
                    Text("\(ok) de \(total) pruebas correctas · \(String(format: "%.0f", elapsed * 1000)) ms")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityIdentifier("diagnostics.count")
                }
            }
            Text("Se prueban calendario, recordatorios, frases de «Añadir», hábitos, rutinas, retos, entrenos, Salud, DetoxM y guardado. Se hace sobre una copia en memoria: tus datos y avisos no se tocan.")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(.vertical, 6)
    }

    private func run() async {
        running = true
        await Task.yield()
        let start = Date()
        logic = await Diagnostics.runLogic()
        elapsed = Date().timeIntervalSince(start)
        system = await Diagnostics.systemStatus(store: store)
        running = false
        haptic(failures.isEmpty ? .success : .error)
    }

    private var checked: Set<String> { Set(checkedRaw.split(separator: ",").map(String.init)) }

    private func toggle(_ item: ManualCheck) {
        var set = checked
        if set.contains(item.id) { set.remove(item.id) } else { set.insert(item.id) }
        checkedRaw = set.sorted().joined(separator: ",")
        haptic(.selection)
    }

    private func haptic(_ kind: Haptic) {
        guard store.data.hapticsEnabled else { return }
        switch kind {
        case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .error: UINotificationFeedbackGenerator().notificationOccurred(.error)
        case .selection: UISelectionFeedbackGenerator().selectionChanged()
        }
    }

    private enum Haptic { case success, error, selection }
}

/// Lista de pruebas de una sección: plegada si todo va bien, abierta si algo falla.
private struct SectionChecks: View {
    let checks: [DiagnosticCheck]
    @State private var expanded = false

    var body: some View {
        let failed = checks.filter { !$0.passed }
        ForEach(failed) { CheckRow(check: $0) }
        DisclosureGroup(isExpanded: $expanded) {
            ForEach(checks.filter(\.passed)) { CheckRow(check: $0) }
        } label: {
            Text(failed.isEmpty ? "Todas correctas (\(checks.count))" : "Correctas (\(checks.count - failed.count))")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
    }
}

private struct CheckRow: View {
    let check: DiagnosticCheck

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(tint)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(check.name)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                if !check.detail.isEmpty {
                    Text(check.detail)
                        .font(.footnote)
                        .foregroundStyle(check.level == .fail ? Theme.danger : Theme.textSecondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var icon: String {
        switch check.level {
        case .pass: "checkmark.circle.fill"
        case .fail: "xmark.octagon.fill"
        case .info: "info.circle"
        case .warning: "exclamationmark.circle"
        }
    }

    private var tint: Color {
        switch check.level {
        case .pass: Theme.positive
        case .fail: Theme.danger
        case .info: Theme.textSecondary
        case .warning: Theme.warning
        }
    }
}

/// Pasos para probar la app a mano, pantalla por pantalla.
struct ManualCheck: Identifiable {
    let id: String
    let title: String
    let how: String

    static let all: [ManualCheck] = [
        ManualCheck(id: "capture", title: "Añadir con una frase",
                    how: "Toca + y escribe «Dentista mañana a las 17:30». Guarda: debe aparecer en Agenda mañana a las 17:30."),
        ManualCheck(id: "reminder", title: "Recordatorios",
                    how: "Inicio → Recordatorios. Completa uno, aplaza otro a mañana y borra uno y pulsa «Deshacer»."),
        ManualCheck(id: "event", title: "Eventos en la Agenda",
                    how: "Mantén pulsado + → Evento. Crea uno, ábrelo para editarlo y comprueba el aviso 10 min antes."),
        ManualCheck(id: "habit", title: "Hábitos y progreso del día",
                    how: "Marca un hábito en Inicio o Rutina: el anillo del día y la racha deben subir."),
        ManualCheck(id: "routine", title: "Rutinas",
                    how: "Rutina → abre una rutina y marca sus pasos hasta completarla."),
        ManualCheck(id: "challenge", title: "Retos",
                    how: "Rutina → Retos. Empieza uno de 7 días y marca el día de hoy."),
        ManualCheck(id: "workout", title: "Entreno en modo foco",
                    how: "Entreno → ▶︎. Ajusta reps y peso con − / +, toca «Completar serie» y mira la cuenta atrás del descanso."),
        ManualCheck(id: "rest", title: "Aviso de descanso",
                    how: "Completa una serie y sal de la app: al acabar el descanso debe llegar «Descanso terminado»."),
        ManualCheck(id: "finish", title: "Guardar un entreno",
                    how: "Toca el reloj (arriba a la derecha) → «Terminar y guardar». Debe salir en Actividad y en «Tu semana»."),
        ManualCheck(id: "health", title: "Salud con tus datos",
                    how: "Salud → Conectar con Salud y acepta. Compara sueño y pasos con los de la app Salud."),
        ManualCheck(id: "detox", title: "DetoxM",
                    how: "Salud → DetoxM. Cambia la categoría de una app y empieza y para una desconexión."),
        ManualCheck(id: "widgets", title: "Widgets",
                    how: "Mantén pulsada la pantalla de inicio → Editar → Añadir widget → Ritmo. Añade «Hábitos», marca uno desde el widget y abre Life OS: debe aparecer marcado."),
        ManualCheck(id: "theme", title: "Modo claro y oscuro",
                    how: "Ajustes → Tema. Prueba Claro y Oscuro y recorre todas las pestañas."),
        ManualCheck(id: "persist", title: "Se guarda todo",
                    how: "Cierra Life OS del todo (desliza hacia arriba) y ábrela: todo lo anterior debe seguir ahí."),
        ManualCheck(id: "backup", title: "Copia de seguridad",
                    how: "Ajustes → Copia de seguridad → elige una carpeta de iCloud Drive. Sal de Life OS y comprueba en Archivos que aparece LifeOS-copia.json. Después, «Restaurar desde una copia…» con ese archivo."),
    ]
}
