import SwiftUI

/// Bienvenida en tres pasos: qué es Ritmo, cómo te llamas y con qué quieres empezar.
struct OnboardingView: View {
    @EnvironmentObject var store: AppStore
    @State private var page = 0
    @State private var name = ""
    @State private var pickedHabits: Set<String> = ["Beber agua", "Leer 20 páginas"]
    @State private var pickedPlan: String? = nil

    private let habitIdeas: [(String, String, HabitKind, Int, Int)] = [
        ("Beber agua", "drop.fill", .count, 8, 0),
        ("Leer 20 páginas", "book.fill", .check, 1, 3),
        ("Meditar", "leaf.fill", .minutes, 10, 1),
        ("Caminar 8.000 pasos", "figure.walk", .check, 1, 5),
        ("Sin móvil en la cama", "iphone.slash", .check, 1, 4),
        ("Dormir 8 horas", "bed.double.fill", .check, 1, 2),
    ]

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ConcentricBackground()
            VStack(spacing: 0) {
                TabView(selection: $page) {
                    welcome.tag(0)
                    about.tag(1)
                    start.tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.snappy, value: page)

                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { i in
                        Capsule()
                            .fill(i == page ? Theme.inverse : Theme.fillStrong)
                            .frame(width: i == page ? 22 : 7, height: 7)
                    }
                }
                .animation(.snappy, value: page)
                .padding(.bottom, 18)

                PrimaryButton(title: page < 2 ? "Continuar" : "Empezar", systemImage: page < 2 ? nil : "arrow.right") {
                    if page < 2 { page += 1 } else { finish() }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer()
            Text("ritmo")
                .font(.system(size: 54, weight: .bold, design: .rounded))
            Text("Tu agenda, tus recordatorios, tus entrenos y tus hábitos.\nEn un solo sitio, a tu ritmo.")
                .font(.title3)
                .foregroundStyle(Theme.textSecondary)
            VStack(alignment: .leading, spacing: 16) {
                feature("calendar", Theme.calendar, "Agenda", "Día, semana y mes. Escribe \"Dentista mañana a las 5\" y listo.")
                feature("bell.fill", Theme.reminder, "Recordatorios", "Vacía la cabeza y ordénalo después con un toque.")
                feature("dumbbell.fill", Theme.workout, "Entreno", "Planes, series, descansos y récords personales.")
                feature("laurel.leading", Theme.habit, "Hábitos y retos", "Rachas, rutinas y retos de 24 h a 66 días.")
            }
            .padding(.top, 8)
            Spacer()
        }
        .padding(.horizontal, 28)
    }

    private func feature(_ icon: String, _ tint: Color, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            IconBadge(systemName: icon, tint: tint, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.Font.headline)
                Text(text).font(.subheadline).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer()
            Text("¿Cómo te llamas?")
                .font(Theme.Font.largeTitle)
            TextField("Tu nombre", text: $name)
                .font(.system(.title2, design: .rounded).weight(.semibold))
                .textInputAutocapitalization(.words)
                .padding(18)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.fill))
            Text("Apariencia")
                .font(Theme.Font.headline)
                .padding(.top, 10)
            Picker("Apariencia", selection: $store.data.appearance) {
                ForEach(Appearance.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 28)
    }

    private var start: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Empieza con algo pequeño")
                    .font(Theme.Font.largeTitle)
                    .padding(.top, 40)
                Text("Elige un par de hábitos. Podrás cambiarlos cuando quieras.")
                    .foregroundStyle(Theme.textSecondary)
                FlowChips(items: habitIdeas.map { ($0.0, $0.1) }, selected: $pickedHabits)

                Text("¿Entrenas?")
                    .font(Theme.Font.section)
                    .padding(.top, 10)
                VStack(spacing: 10) {
                    ForEach(StarterPlans.all) { plan in
                        Button {
                            pickedPlan = pickedPlan == plan.id ? nil : plan.id
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(plan.name).font(Theme.Font.headline)
                                    Text("\(plan.level) · \(Set(plan.templates.flatMap(\.weekdays)).count) días/semana")
                                        .font(.caption).foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                                Image(systemName: pickedPlan == plan.id ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(pickedPlan == plan.id ? Theme.workout : Theme.textTertiary)
                            }
                            .foregroundStyle(Theme.textPrimary)
                            .card(padding: 14, radius: 18)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text("Ahora no entreno: no elijas ninguno.")
                    .font(.caption).foregroundStyle(Theme.textTertiary)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
    }

    private func finish() {
        store.data.userName = name.trimmingCharacters(in: .whitespaces)
        // Sustituye los hábitos de ejemplo por los elegidos.
        store.data.habits = habitIdeas.filter { pickedHabits.contains($0.0) }.map {
            Habit(name: $0.0, icon: $0.1, colorIndex: $0.4, kind: $0.2, target: $0.3)
        }
        if let id = pickedPlan, let plan = StarterPlans.all.first(where: { $0.id == id }) {
            store.install(plan)
        }
        store.data.onboarded = true
        NotificationService.requestAuthorizationIfNeeded()
    }
}

/// Chips seleccionables que se reparten en varias filas.
struct FlowChips: View {
    let items: [(String, String)]
    @Binding var selected: Set<String>

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(items.indices, id: \.self) { i in
                let item = items[i]
                let on = selected.contains(item.0)
                Button {
                    if on { selected.remove(item.0) } else { selected.insert(item.0) }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: item.1)
                        Text(item.0)
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .foregroundStyle(on ? Theme.onInverse : Theme.textPrimary)
                    .background(Capsule().fill(on ? Theme.inverse : Theme.fill))
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.selection, trigger: on)
            }
        }
    }
}

/// Layout que coloca las vistas en filas y salta de línea cuando no caben.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, width: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            width = max(width, x - spacing)
        }
        return CGSize(width: width, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
