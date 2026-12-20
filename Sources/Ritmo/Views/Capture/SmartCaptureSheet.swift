import SwiftUI

/// Captura rápida: escribe como hablas y Ritmo entiende si es un evento o un recordatorio.
struct SmartCaptureSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var defaultDate: Date? = nil

    @State private var text = ""
    @State private var kindOverride: SmartParse.Kind?
    @State private var saved = 0
    @FocusState private var focused: Bool

    private var parsed: SmartParse {
        var p = SmartParser.parse(text)
        if p.date == nil, let defaultDate, !defaultDate.isSameDay(Date()) { p.date = defaultDate.startOfDay }
        return p
    }

    private var kind: SmartParse.Kind { kindOverride ?? parsed.kind }

    private let examples = [
        "Dentista mañana a las 17:30",
        "Recuérdame llamar a mamá el viernes",
        "Cena con Ana el sábado a las 21 2h",
        "Pagar el alquiler el 1 de enero !",
        "Café en 30 minutos",
    ]

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 12) {
                    IconBadge(systemName: kind == .event ? "calendar" : "bell.fill",
                              tint: kind == .event ? Theme.calendar : Theme.reminder, size: 40)
                        .contentTransition(.symbolEffect(.replace))
                    TextField("¿Qué tienes en mente?", text: $text, axis: .vertical)
                        .font(.system(.title3, design: .rounded).weight(.semibold))
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit(save)
                        .lineLimit(1...4)
                }

                if !text.trimmingCharacters(in: .whitespaces).isEmpty {
                    preview
                        .transition(.move(edge: .top).combined(with: .opacity))
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Prueba a escribir…")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                        ForEach(examples, id: \.self) { ex in
                            Button {
                                text = ex
                            } label: {
                                HStack {
                                    Image(systemName: "arrow.turn.down.right").foregroundStyle(Theme.textTertiary)
                                    Text(ex).foregroundStyle(Theme.textPrimary)
                                    Spacer()
                                }
                                .font(.subheadline)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .transition(.opacity)
                }

                Spacer(minLength: 0)
            }
            .padding(20)
            .animation(.snappy, value: text.isEmpty)
            .animation(.snappy, value: kind)
            .background(Theme.background)
            .navigationTitle("Añadir")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: save)
                        .fontWeight(.bold)
                        .disabled(parsed.title.isEmpty)
                }
            }
            .onAppear { focused = true }
            .sensoryFeedback(.success, trigger: saved)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Button { kindOverride = .event } label: {
                    Chip(title: "Evento", systemImage: "calendar", selected: kind == .event, tint: Theme.calendar)
                }
                Button { kindOverride = .reminder } label: {
                    Chip(title: "Recordatorio", systemImage: "bell", selected: kind == .reminder, tint: Theme.reminder)
                }
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 6) {
                Text(parsed.title.isEmpty ? "Sin título" : parsed.title)
                    .font(Theme.Font.headline)
                    .foregroundStyle(Theme.textPrimary)
                HStack(spacing: 6) {
                    Image(systemName: parsed.date == nil ? "tray" : (parsed.hasTime ? "clock" : "calendar"))
                    Text(parsed.summary.isEmpty
                         ? (kind == .event ? "Hoy · sin hora" : "Bandeja · sin fecha")
                         : parsed.summary)
                }
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                if kind == .reminder && parsed.hasTime {
                    Label("Te avisaré con una notificación", systemImage: "bell.badge")
                        .font(.caption)
                        .foregroundStyle(Theme.reminder)
                }
                if kind == .event && parsed.hasTime {
                    Label("Aviso 10 min antes", systemImage: "bell.badge")
                        .font(.caption)
                        .foregroundStyle(Theme.calendar)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(padding: 14, radius: 18)

            Text("Pulsa Intro para guardar y seguir añadiendo.")
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)
        }
    }

    private func save() {
        let p = parsed
        guard !p.title.isEmpty else { return }
        let message = store.capture(p, as: kind)
        if p.hasTime { NotificationService.requestAuthorizationIfNeeded() }
        store.show(message, icon: kind == .event ? "calendar.badge.checkmark" : "bell.fill")
        saved += 1
        text = ""
        kindOverride = nil
        focused = true
    }
}
