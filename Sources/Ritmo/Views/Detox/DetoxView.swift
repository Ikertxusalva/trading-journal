import SwiftUI
import Charts

// MARK: - DetoxM

/// Métricas de uso del móvil: productividad, tiempo improductivo, tiempo sin
/// móvil, uso por horas y por app, y sesiones de desconexión.
struct DetoxView: View {
    @EnvironmentObject var store: AppStore
    @State private var date = Date().startOfDay
    @State private var showFocus = false
    @State private var showAllApps = false
    @State private var connectError: String?
    @State private var detoxGoal = 30

    private var isToday: Bool { date.isSameDay(Date()) }

    var body: some View {
        let s = store.detoxSummary(on: date)
        ScrollView {
            VStack(spacing: 16) {
                header
                daySwitcher
                if s.hasData {
                    heroCard(s)
                    metricsGrid(s)
                    hourlyCard
                    appsCard
                } else {
                    DashedEmptyState(
                        text: isToday ? "Aún no hay datos de uso de hoy" : "Sin datos de uso este día",
                        systemImage: "hourglass",
                        height: 150)
                }
                sessionCard(s)
                if !store.data.screenTimeLinked { connectCard }
            }
            .padding(.horizontal, Theme.padding)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .animation(.snappy, value: date)
        }
        .scrollIndicators(.hidden)
        .background { ZStack(alignment: .top) { Theme.background; ConcentricBackground() }.ignoresSafeArea() }
        .fullScreenCover(isPresented: $showFocus) { DetoxFocusView() }
        .alert("Tiempo de uso", isPresented: Binding(get: { connectError != nil }, set: { if !$0 { connectError = nil } })) {
            Button("Usar datos de ejemplo") { store.loadDemoUsage() }
            Button("Cerrar", role: .cancel) {}
        } message: {
            Text(connectError ?? "")
        }
    }

    // MARK: Cabecera

    private var header: some View {
        HStack(alignment: .top) {
            ScreenHeader(title: "DetoxM", subtitle: "Tu tiempo de pantalla, sin juicios.",
                         eyebrow: store.data.screenTimeLinked ? "Tiempo de uso · conectado" : "Métricas de uso")
            Menu {
                Picker("Límite diario", selection: Binding(get: { store.data.dailyLimitMinutes },
                                                           set: { store.data.dailyLimitMinutes = $0 })) {
                    ForEach([60, 90, 120, 180, 240, 300], id: \.self) { m in
                        Text("Límite: \((m * 60).usageLong)").tag(m)
                    }
                }
                Button { store.loadDemoUsage() } label: { Label("Cargar datos de ejemplo", systemImage: "wand.and.stars") }
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.stroke))
            }
            .foregroundStyle(Theme.textPrimary)
            .accessibilityLabel("Opciones de DetoxM")
        }
    }

    private var daySwitcher: some View {
        HStack {
            Button { date = date.adding(days: -1) } label: {
                Image(systemName: "chevron.left").frame(width: 36, height: 36)
            }
            .accessibilityLabel("Día anterior")
            Spacer()
            VStack(spacing: 2) {
                Text(isToday ? "Hoy" : date.formatted("EEEEdMMMM").sentenceCased)
                    .font(.headline)
                    .contentTransition(.numericText())
                if !isToday {
                    Button("Volver a hoy") { date = Date().startOfDay }
                        .font(Theme.Font.label)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer()
            Button { date = date.adding(days: 1) } label: {
                Image(systemName: "chevron.right").frame(width: 36, height: 36)
            }
            .disabled(isToday)
            .opacity(isToday ? 0.3 : 1)
            .accessibilityLabel("Día siguiente")
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
    }

    // MARK: Productividad

    private func productivityColor(_ p: Double) -> Color {
        p >= 0.6 ? Theme.positive : (p >= 0.3 ? Theme.warning : Theme.danger)
    }

    private func heroCard(_ s: DetoxSummary) -> some View {
        let color = productivityColor(s.productivity)
        let avg = store.weeklyAverageUsage(before: date)
        return HStack(spacing: 18) {
            ZStack {
                ProgressRing(progress: s.productivity, lineWidth: 9, color: color)
                VStack(spacing: 2) {
                    MonoLabel(text: "Productividad")
                        .minimumScaleFactor(0.7)
                    BigNumber(value: s.productivity * 100, decimals: 0, suffix: "%", size: 30, color: color)
                }
                .padding(.horizontal, 12)
            }
            .frame(width: 132, height: 132)

            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    MonoLabel(text: "Tiempo improductivo")
                    Text(s.unproductive.usageLong)
                        .font(.system(size: 26, weight: .semibold).monospacedDigit())
                        .tracking(-0.8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                VStack(alignment: .leading, spacing: 4) {
                    MonoLabel(text: "Tiempo total")
                    Text(s.total.usageLong)
                        .font(.system(.title3).weight(.semibold).monospacedDigit())
                    if let avg, avg > 0 {
                        let delta = Double(s.total - avg) / Double(avg)
                        HStack(spacing: 3) {
                            Image(systemName: delta > 0 ? "arrow.up.right" : "arrow.down.right")
                            Text("\(Int(abs(delta) * 100))% vs media")
                        }
                        .font(Theme.Font.mono)
                        .foregroundStyle(delta > 0 ? Theme.danger : Theme.positive)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.textPrimary)
        .card()
        .accessibilityElement(children: .combine)
    }

    // MARK: Métricas

    private func metricsGrid(_ s: DetoxSummary) -> some View {
        let limit = store.data.dailyLimitMinutes * 60
        let overLimit = s.total > limit
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            DetoxTile(label: "Sin móvil", value: s.offline.usageLong,
                      footnote: "\(Int(s.offlineShare * 100))% del día",
                      progress: s.offlineShare, tint: Theme.positive)
            DetoxTile(label: "Límite diario", value: "\(Int(min(9.99, Double(s.total) / Double(max(1, limit))) * 100))%",
                      footnote: overLimit ? "Superado en \((s.total - limit).usageLong)" : "Quedan \((limit - s.total).usageLong)",
                      progress: Double(s.total) / Double(max(1, limit)),
                      tint: overLimit ? Theme.danger : Theme.warning)
            DetoxTile(label: "Desbloqueos", value: "\(s.pickups)",
                      footnote: s.firstPickup.map { "Primero a las \($0.timeString)" } ?? "—",
                      progress: nil, tint: Theme.info)
            DetoxTile(label: "Desconexión", value: s.detoxSeconds > 0 ? s.detoxSeconds.usageLong : "0min",
                      footnote: { let n = store.detoxSessions(on: date).count; return "\(n) \(n == 1 ? "sesión" : "sesiones")" }(),
                      progress: nil, tint: Theme.brand)
        }
    }

    // MARK: Uso por horas

    private struct HourPoint: Identifiable {
        let id = UUID()
        let hour: Int
        let kind: String
        let minutes: Double
    }

    private var hourlyCard: some View {
        let hours = store.hourly(on: date)
        let points: [HourPoint] = hours.enumerated().flatMap { (i, h) -> [HourPoint] in
            [HourPoint(hour: i, kind: "Productiva", minutes: Double(h.productive) / 60),
             HourPoint(hour: i, kind: "Neutral", minutes: Double(h.neutral) / 60),
             HourPoint(hour: i, kind: "Improductiva", minutes: -Double(h.unproductive) / 60)]
        }
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Uso por horas").font(Theme.Font.headline)
                Spacer()
                MonoLabel(text: "min")
            }
            Chart(points) { p in
                BarMark(x: .value("Hora", p.hour), y: .value("Minutos", p.minutes), width: .fixed(7))
                    .foregroundStyle(by: .value("Tipo", p.kind))
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                RuleMark(y: .value("Cero", 0))
                    .foregroundStyle(Theme.stroke)
                    .lineStyle(StrokeStyle(lineWidth: 1))
            }
            .chartForegroundStyleScale([
                "Productiva": Theme.positive,
                "Neutral": Theme.textTertiary,
                "Improductiva": Theme.danger,
            ])
            .chartXScale(domain: -0.5...23.5)
            .chartXAxis {
                AxisMarks(values: [0, 6, 12, 18]) { v in
                    AxisValueLabel {
                        if let h = v.as(Int.self) { Text("\(h)").font(Theme.Font.label) }
                    }
                }
            }
            .chartYAxis(.hidden)
            .chartLegend(position: .bottom, alignment: .leading, spacing: 10)
            .frame(height: 170)
            .accessibilityLabel("Gráfica de uso por horas: productivo arriba, improductivo abajo")
        }
        .card()
    }

    // MARK: Apps

    private var appsCard: some View {
        let apps = store.apps(on: date)
        let shown = showAllApps ? apps : Array(apps.prefix(6))
        let maxSeconds = max(1, apps.first?.seconds ?? 1)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Apps").font(Theme.Font.headline)
                Spacer()
                MonoLabel(text: "\(apps.count) apps")
            }
            .padding(.bottom, 8)
            ForEach(shown) { app in
                AppUsageRow(app: app, category: store.category(of: app),
                            share: Double(app.seconds) / Double(maxSeconds)) { cat in
                    withAnimation(.snappy) { store.setCategory(cat, for: app) }
                }
                if app.id != shown.last?.id { Divider().overlay(Theme.stroke) }
            }
            if apps.count > 6 {
                Button {
                    withAnimation(.snappy) { showAllApps.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Text(showAllApps ? "Ver menos" : "Ver todas (\(apps.count))")
                        Image(systemName: showAllApps ? "chevron.up" : "chevron.down")
                            .font(.caption2.weight(.bold))
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                }
            }
        }
        .card()
    }

    // MARK: Desconexión

    private func sessionCard(_ s: DetoxSummary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if let active = store.activeDetox {
                HStack(spacing: 8) {
                    StatusDot(color: Theme.positive)
                    MonoLabel(text: "Desconectado desde las \(active.start.timeString)", color: Theme.positive)
                }
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    Text(active.duration.clock)
                        .font(.system(size: 44, weight: .semibold).monospacedDigit())
                        .tracking(-1.2)
                }
                SegmentedBar(progress: active.duration / Double(active.goalMinutes * 60), segments: 10, tint: Theme.positive)
                HStack(spacing: 10) {
                    SecondaryButton(title: "Pantalla completa", systemImage: "arrow.up.left.and.arrow.down.right") { showFocus = true }
                    PrimaryButton(title: "Terminar", systemImage: "stop.fill") {
                        withAnimation(.snappy) { store.stopDetox() }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Desconecta un rato").font(Theme.Font.headline)
                    Text("Deja el móvil, te avisamos cuando se cumpla el tiempo.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                HStack(spacing: 8) {
                    ForEach([15, 30, 60, 120], id: \.self) { m in
                        Button { detoxGoal = m } label: {
                            Chip(title: m < 60 ? "\(m) min" : "\(m / 60) h", selected: detoxGoal == m, tint: Theme.inverse)
                        }
                        .buttonStyle(.plain)
                    }
                }
                PrimaryButton(title: "Empezar desconexión", systemImage: "leaf.fill") {
                    withAnimation(.snappy) { store.startDetox(minutes: detoxGoal) }
                    showFocus = true
                }
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .card()
    }

    // MARK: Conexión con Tiempo de uso

    private var connectCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconBadge(systemName: "hourglass", tint: Theme.brand)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Conecta Tiempo de uso").font(Theme.Font.headline)
                    Text("Usa los datos de tu iPhone: minutos por app, desbloqueos y uso por horas. Todo se queda en tu dispositivo.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            PrimaryButton(title: "Conectar", systemImage: "link") {
                Task {
                    if let error = await ScreenTimeService.requestAuthorization() {
                        connectError = error
                    } else {
                        store.data.screenTimeLinked = true
                        store.show("Tiempo de uso conectado", icon: "hourglass")
                    }
                }
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .card()
    }
}

// MARK: - Componentes

struct DetoxTile: View {
    let label: String
    let value: String
    let footnote: String
    var progress: Double?
    var tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(tint).frame(width: 6, height: 6)
                MonoLabel(text: label)
            }
            Text(value)
                .font(.system(size: 26, weight: .semibold).monospacedDigit())
                .tracking(-0.8)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            Spacer(minLength: 0)
            if let progress {
                SegmentedBar(progress: progress, segments: 6, tint: tint, height: 5)
            }
            Text(footnote)
                .font(Theme.Font.mono)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, minHeight: 124, alignment: .leading)
        .foregroundStyle(Theme.textPrimary)
        .card(padding: 14)
        .accessibilityElement(children: .combine)
    }
}

/// Fila de app: monograma, nombre, categoría editable y tiempo.
struct AppUsageRow: View {
    let app: AppUsage
    let category: AppCategory
    var share: Double
    var onCategory: (AppCategory) -> Void

    private var categoryColor: Color {
        switch category {
        case .productive: Theme.positive
        case .neutral: Theme.textSecondary
        case .unproductive: Theme.danger
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            AppMonogram(name: app.name)
            VStack(alignment: .leading, spacing: 3) {
                Text(app.name)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                Menu {
                    ForEach(AppCategory.allCases) { c in
                        Button { onCategory(c) } label: {
                            Label(c.title, systemImage: c == category ? "checkmark" : c.icon)
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text(category.title)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(categoryColor)
                }
                .accessibilityLabel("Categoría: \(category.title). Cambiar")
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 6) {
                Text(app.seconds.usageText)
                    .font(.system(.callout, design: .monospaced).weight(.semibold))
                Capsule().fill(categoryColor.opacity(0.85))
                    .frame(width: max(4, 56 * share), height: 3)
            }
        }
        .padding(.vertical, 10)
        .foregroundStyle(Theme.textPrimary)
    }
}

/// Icono genérico de app: inicial sobre un color estable derivado del nombre.
struct AppMonogram: View {
    let name: String
    var size: CGFloat = 40

    var body: some View {
        let hash = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        let tint = Theme.color(hash)
        Text(String(name.prefix(1)).uppercased())
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).fill(tint.opacity(0.14)))
            .overlay(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).strokeBorder(tint.opacity(0.25)))
            .accessibilityHidden(true)
    }
}

// MARK: - Modo desconexión (pantalla completa)

struct DetoxFocusView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ConcentricBackground(height: 600)
            VStack(spacing: 28) {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(Theme.fill))
                    }
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityLabel("Cerrar")
                }
                Spacer()
                if let s = store.activeDetox {
                    MonoLabel(text: "Modo desconexión")
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        let progress = s.duration / Double(s.goalMinutes * 60)
                        ZStack {
                            ProgressRing(progress: progress, lineWidth: 6, color: Theme.positive)
                            VStack(spacing: 6) {
                                Text(s.duration.clock)
                                    .font(.system(size: 54, weight: .semibold).monospacedDigit())
                                    .tracking(-1.6)
                                Text("de \((s.goalMinutes * 60).usageLong)")
                                    .font(Theme.Font.mono)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                        .frame(width: 260, height: 260)
                    }
                    Text("Deja el móvil boca abajo.\nTe avisamos al terminar.")
                        .multilineTextAlignment(.center)
                        .font(.callout)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    PrimaryButton(title: "Terminar desconexión", systemImage: "stop.fill") {
                        store.stopDetox()
                        dismiss()
                    }
                } else {
                    Text("No hay ninguna desconexión en curso.")
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                }
            }
            .foregroundStyle(Theme.textPrimary)
            .padding(Theme.padding)
        }
    }
}
