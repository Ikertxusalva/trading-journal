import SwiftUI
import Charts

/// Salud → Watch: sueño por fases, constantes nocturnas y corazón, con los
/// datos que el Apple Watch (o cualquier pulsera que escriba en Salud) guarda.
struct WatchView: View {
    @EnvironmentObject var store: AppStore
    @State private var error: String?
    @State private var loading = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ScreenHeader(title: "Watch", subtitle: "Sueño y corazón de tu reloj o pulsera.",
                             eyebrow: deviceLine)
                if let h = store.health, !hasWatchData(h) {
                    emptyCard
                    devicesCard(h)
                } else if let h = store.health, let night = lastNight(h) ?? h.today {
                    sleepCard(h, night)
                    stagesChart(h)
                    nightVitals(h, night)
                    heartCard(h)
                    restingChart(h)
                    eventsCard(h)
                    devicesCard(h)
                    Text("Datos de tu reloj o pulsera a través de la app Salud. La puntuación de sueño es una estimación propia; nada de esto es un diagnóstico médico.")
                        .font(.caption2)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.top, 4)
                } else {
                    connectCard
                }
            }
            .padding(.horizontal, Theme.padding)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .scrollIndicators(.hidden)
        .refreshable { await store.refreshHealth() }
        .background { ZStack(alignment: .top) { Theme.background; ConcentricBackground() }.ignoresSafeArea() }
        .task { await store.refreshHealth() }
        .alert("Salud", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("Usar datos de ejemplo") { store.loadDemoHealth() }
            Button("Cerrar", role: .cancel) {}
        } message: { Text(error ?? "") }
    }

    /// "+0.3 °", "-1.2 rpm" o "0.0 °" (sin el «-0.0» del redondeo).
    static func signed(_ v: Double, unit: String) -> String {
        let r = (v * 10).rounded() / 10
        return r == 0 ? String(format: "0.0%@", unit) : String(format: "%+.1f%@", r, unit)
    }

    private var deviceLine: String {
        guard let h = store.health else { return "Apple Watch y pulseras" }
        if h.source == HealthSnapshot.demoSource { return "Datos de ejemplo" }
        return h.devices?.prefix(2).joined(separator: " · ") ?? "App Salud"
    }

    private func hasWatchData(_ h: HealthSnapshot) -> Bool {
        h.days.contains { $0.sleepMinutes > 0 || $0.heartAvg != nil || $0.restingHR != nil }
    }

    private var emptyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "applewatch.slash")
                .font(.system(size: 26)).foregroundStyle(Theme.textSecondary)
            Text("Aún no hay datos del reloj")
                .font(.system(size: 22, weight: .semibold)).tracking(-0.5)
            Text("Salud está conectada, pero no tiene sueño ni pulso de los últimos 30 días. Lleva puesto el Apple Watch (también para dormir) o activa «Apple Health» en la app de tu pulsera.")
                .font(.subheadline).foregroundStyle(Theme.textSecondary)
            SecondaryButton(title: "Ver con datos de ejemplo", systemImage: "wand.and.stars") { store.loadDemoHealth() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Theme.textPrimary)
        .card()
    }

    /// La última noche con sueño registrado (hoy, o el día más reciente).
    private func lastNight(_ h: HealthSnapshot) -> HealthDay? {
        h.days.last { $0.sleepMinutes > 0 }
    }

    // MARK: Sueño

    private func sleepCard(_ h: HealthSnapshot, _ n: HealthDay) -> some View {
        let score = h.sleepScore(on: n.date)
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 18) {
                ZStack {
                    SegmentedRing(progress: Double(score ?? 0) / 100, segments: 16, lineWidth: 8, showKnob: false)
                    VStack(spacing: 0) {
                        Text(score.map(String.init) ?? "—")
                            .font(.system(size: 38, weight: .light).monospacedDigit())
                            .tracking(-1.2)
                        MonoLabel(text: "Sueño")
                    }
                }
                .frame(width: 120, height: 120)
                VStack(alignment: .leading, spacing: 6) {
                    MonoLabel(text: n.date.isSameDay(Date()) ? "Anoche" : n.date.formatted("EEEEd"))
                    Text(score.map(HealthSnapshot.sleepScoreLabel) ?? "Sin datos")
                        .font(.system(size: 22, weight: .semibold)).tracking(-0.4)
                    Text(n.sleepMinutes.hoursMinutes)
                        .font(.subheadline.weight(.medium))
                    if let bed = n.bedtime, let wake = n.wakeTime {
                        Label("\(bed.timeString) – \(wake.timeString)", systemImage: "bed.double")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer(minLength: 0)
            }
            if n.hasStages {
                StageBar(day: n)
            } else {
                Text("Tu reloj o pulsera no ha guardado fases de sueño. Duerme con el Apple Watch puesto para verlas.")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(18)
        .background(AuroraBackground(intensity: 0.8))
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.stroke))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("watch.sleep")
    }

    private func stagesChart(_ h: HealthSnapshot) -> some View {
        let nights = h.days.suffix(7).filter(\.hasStages)
        return Group {
            if !nights.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Fases de sueño").font(Theme.Font.headline)
                        Spacer()
                        MonoLabel(text: "7 noches")
                    }
                    Chart {
                        ForEach(nights) { d in
                            ForEach(SleepStage.allCases) { stage in
                                BarMark(x: .value("Día", d.date, unit: .day),
                                        y: .value("Horas", Double(stage.minutes(d)) / 60))
                                    .foregroundStyle(by: .value("Fase", stage.title))
                            }
                        }
                    }
                    .chartForegroundStyleScale(domain: SleepStage.allCases.map(\.title),
                                               range: SleepStage.allCases.map(\.color))
                    .chartLegend(position: .bottom, spacing: 10)
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day)) { v in
                            AxisValueLabel(centered: true) {
                                if let d = v.as(Date.self) {
                                    Text(["D", "L", "M", "X", "J", "V", "S"][Calendar.app.component(.weekday, from: d) - 1])
                                        .font(Theme.Font.label)
                                }
                            }
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .trailing, values: [0, 4, 8]) { v in
                            AxisGridLine().foregroundStyle(Theme.stroke)
                            AxisValueLabel { if let x = v.as(Int.self) { Text("\(x)h").font(Theme.Font.label) } }
                        }
                    }
                    .frame(height: 170)
                }
                .card()
            }
        }
    }

    private func nightVitals(_ h: HealthSnapshot, _ n: HealthDay) -> some View {
        let tempBase = h.baseline(\.wristTemp, before: n.date)
        let respBase = h.baseline(\.respiratoryRate, before: n.date)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Mientras dormías").font(Theme.Font.headline)
            HStack(spacing: 10) {
                HealthTile(icon: "drop.degreesign", tint: Theme.steps, label: "Oxígeno",
                           value: n.spo2.map { "\(Int($0.rounded())) %" } ?? "—",
                           delta: n.spo2.map { $0 >= 95 ? "normal" : "bajo" }, good: (n.spo2 ?? 100) >= 95)
                HealthTile(icon: "lungs", tint: Theme.positive, label: "Respiración",
                           value: n.respiratoryRate.map { String(format: "%.1f", $0) } ?? "—",
                           delta: n.respiratoryRate.flatMap { v in respBase.map { Self.signed(v - $0, unit: " rpm") } },
                           good: abs((n.respiratoryRate ?? 0) - (respBase ?? 0)) < 1.5)
                HealthTile(icon: "thermometer.medium", tint: Theme.energy, label: "Temp. muñeca",
                           value: n.wristTemp.flatMap { v in tempBase.map { Self.signed(v - $0, unit: " °") } } ?? "—",
                           delta: n.wristTemp == nil ? nil : "vs tu media",
                           good: abs((n.wristTemp ?? 0) - (tempBase ?? 0)) < 0.5)
            }
        }
    }

    // MARK: Corazón

    private func heartCard(_ h: HealthSnapshot) -> some View {
        let today = h.days.last { $0.heartAvg != nil } ?? h.today
        let hrvBase = h.baseline(\.hrv, before: Date())
        let rhrBase = h.baseline(\.restingHR, before: Date())
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Corazón").font(Theme.Font.headline)
                Spacer()
                MonoLabel(text: today.map { $0.date.isSameDay(Date()) ? "Hoy" : $0.date.formatted("EEEEd") } ?? "")
            }
            if let d = today, let lo = d.heartMin, let hi = d.heartMax, let avg = d.heartAvg {
                HeartRangeBar(min: lo, avg: avg, max: hi)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                HealthTile(icon: "heart", tint: Theme.heart, label: "En reposo",
                           value: today?.restingHR.map { "\(Int($0)) lpm" } ?? "—",
                           delta: today?.restingHR.flatMap { v in rhrBase.map { String(format: "%+.0f vs media", v - $0) } },
                           good: (today?.restingHR ?? 0) <= (rhrBase ?? .infinity))
                HealthTile(icon: "figure.walk", tint: Theme.steps, label: "Al caminar",
                           value: today?.walkingHR.map { "\(Int($0)) lpm" } ?? "—", delta: nil, good: true)
                HealthTile(icon: "waveform.path.ecg", tint: Theme.positive, label: "VFC",
                           value: today?.hrv.map { "\(Int($0)) ms" } ?? "—",
                           delta: today?.hrv.flatMap { v in hrvBase.map { String(format: "%+.0f vs media", v - $0) } },
                           good: (today?.hrv ?? 0) >= (hrvBase ?? 0))
                HealthTile(icon: "arrow.down.heart", tint: Theme.energy, label: "Recuperación 1 min",
                           value: (h.days.last { $0.hrRecovery != nil }?.hrRecovery).map { "−\(Int($0)) lpm" } ?? "—",
                           delta: "tras entrenar", good: true)
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .card()
        .accessibilityIdentifier("watch.heart")
    }

    private func restingChart(_ h: HealthSnapshot) -> some View {
        let days = h.days.filter { $0.restingHR != nil }
        let values = days.compactMap(\.restingHR)
        return Group {
            if days.count > 2, let lo = values.min(), let hi = values.max() {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("Pulso en reposo").font(Theme.Font.headline)
                        Spacer()
                        MonoLabel(text: "30 días")
                    }
                    Chart(days) { d in
                        LineMark(x: .value("Día", d.date, unit: .day), y: .value("lpm", d.restingHR ?? 0))
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(Theme.heart)
                        AreaMark(x: .value("Día", d.date, unit: .day),
                                 yStart: .value("Base", lo - 3), yEnd: .value("lpm", d.restingHR ?? 0))
                            .interpolationMethod(.catmullRom)
                            .foregroundStyle(LinearGradient(colors: [Theme.heart.opacity(0.25), .clear], startPoint: .top, endPoint: .bottom))
                    }
                    .chartYScale(domain: (lo - 3)...(hi + 3))
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                            AxisValueLabel(format: .dateTime.day(), centered: true).font(Theme.Font.label)
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { v in
                            AxisGridLine().foregroundStyle(Theme.stroke)
                            AxisValueLabel { if let x = v.as(Double.self) { Text("\(Int(x))").font(Theme.Font.label) } }
                        }
                    }
                    .frame(height: 140)
                }
                .card()
            }
        }
    }

    private func eventsCard(_ h: HealthSnapshot) -> some View {
        let e = h.heartEvents ?? HeartEvents()
        return HStack(spacing: 14) {
            IconBadge(systemName: e.total == 0 ? "checkmark.shield" : "bell.badge", tint: e.total == 0 ? Theme.positive : Theme.heart, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text("Avisos del corazón · 30 días").font(Theme.Font.headline)
                Text(e.total == 0 ? "Sin avisos de pulso alto, bajo o ritmo irregular."
                     : [e.high > 0 ? "\(e.high) de pulso alto" : nil,
                        e.low > 0 ? "\(e.low) de pulso bajo" : nil,
                        e.irregular > 0 ? "\(e.irregular) de ritmo irregular" : nil]
                        .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.textPrimary)
        .card(padding: 14, radius: 20)
    }

    // MARK: Aparatos

    private func devicesCard(_ h: HealthSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Aparatos").font(Theme.Font.headline)
            if let devices = h.devices, !devices.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(devices, id: \.self) { name in
                        Label(name, systemImage: name.localizedCaseInsensitiveContains("watch") ? "applewatch" : "sensor.tag.radiowaves.forward")
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Capsule().fill(Theme.fill))
                    }
                }
            }
            Text("¿Usas Garmin, Oura, WHOOP, Polar, Huawei o Amazfit? Activa «Apple Health» en la app de tu pulsera y sus datos aparecerán aquí.")
                .font(.caption).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Theme.textPrimary)
        .card()
    }

    private var connectCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "applewatch.watchface")
                .font(.system(size: 30))
                .foregroundStyle(Theme.heart)
                .frame(width: 56, height: 56)
                .background(Circle().fill(Theme.card))
                .overlay(Circle().strokeBorder(Theme.stroke))
            Text("Conecta tu reloj")
                .font(.system(size: 24, weight: .semibold)).tracking(-0.6)
            Text("Life OS lee de la app Salud las fases de tu sueño, el oxígeno, la respiración, la temperatura de la muñeca y tu pulso. Funciona con Apple Watch y con las pulseras que guardan sus datos en Salud. Nada sale de tu iPhone.")
                .font(.subheadline).foregroundStyle(Theme.textSecondary)
            PrimaryButton(title: loading ? "Conectando…" : "Conectar con Salud", systemImage: "heart.text.square") {
                loading = true
                Task { error = await store.connectHealth(); loading = false }
            }
            SecondaryButton(title: "Ver con datos de ejemplo", systemImage: "wand.and.stars") { store.loadDemoHealth() }
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(20)
        .background(AuroraBackground(intensity: 0.35))
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.stroke))
    }
}

// MARK: - Piezas

enum SleepStage: String, CaseIterable, Identifiable {
    case deep, core, rem, awake
    var id: String { rawValue }
    var title: String {
        switch self {
        case .deep: "Profundo"
        case .core: "Ligero"
        case .rem: "REM"
        case .awake: "Despierto"
        }
    }
    var color: Color {
        switch self {
        case .deep: Color(red: 0.33, green: 0.27, blue: 0.78)
        case .core: Theme.sleep
        case .rem: Theme.steps
        case .awake: Theme.energy
        }
    }
    func minutes(_ d: HealthDay) -> Int {
        switch self {
        case .deep: d.sleepDeep ?? 0
        case .core: d.sleepCore ?? 0
        case .rem: d.sleepREM ?? 0
        case .awake: d.sleepAwake ?? 0
        }
    }
}

/// Barra horizontal con el reparto de fases de una noche.
struct StageBar: View {
    let day: HealthDay

    var body: some View {
        let total = max(1, SleepStage.allCases.map { $0.minutes(day) }.reduce(0, +))
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(SleepStage.allCases) { s in
                        let m = s.minutes(day)
                        if m > 0 {
                            Rectangle().fill(s.color)
                                .frame(width: max(3, geo.size.width * CGFloat(m) / CGFloat(total) - 2))
                        }
                    }
                }
                .clipShape(Capsule())
            }
            .frame(height: 12)
            HStack(spacing: 0) {
                ForEach(SleepStage.allCases) { s in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Circle().fill(s.color).frame(width: 7, height: 7)
                            Text(s.title).font(.caption2).foregroundStyle(Theme.textSecondary)
                        }
                        Text(s.minutes(day).hoursMinutes)
                            .font(.footnote.weight(.semibold).monospacedDigit())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

/// Rango de pulso del día: mínimo, media y máximo sobre una barra 40–180 lpm.
struct HeartRangeBar: View {
    let min: Double
    let avg: Double
    let max: Double
    private let lo = 40.0, hi = 180.0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                let w = geo.size.width
                let x = { (v: Double) in CGFloat((Swift.min(hi, Swift.max(lo, v)) - lo) / (hi - lo)) * w }
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.fill)
                    Capsule()
                        .fill(LinearGradient(colors: [Theme.heart.opacity(0.45), Theme.heart], startPoint: .leading, endPoint: .trailing))
                        .frame(width: Swift.max(8, x(max) - x(min)))
                        .offset(x: x(min))
                    Circle().fill(Theme.card).overlay(Circle().strokeBorder(Theme.heart, lineWidth: 3))
                        .frame(width: 16, height: 16)
                        .offset(x: x(avg) - 8)
                }
            }
            .frame(height: 16)
            HStack {
                stat("Mín.", min)
                Spacer()
                stat("Media", avg)
                Spacer()
                stat("Máx.", max)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pulso de hoy: mínimo \(Int(min)), media \(Int(avg)), máximo \(Int(max)) latidos por minuto")
    }

    private func stat(_ label: String, _ v: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.caption2).foregroundStyle(Theme.textSecondary)
            Text("\(Int(v.rounded())) lpm").font(.subheadline.weight(.semibold).monospacedDigit())
        }
    }
}
