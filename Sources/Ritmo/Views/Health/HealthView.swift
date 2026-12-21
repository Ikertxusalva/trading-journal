import SwiftUI
import Charts

// MARK: - Salud (Cuerpo + DetoxM)

enum HealthSection: String, CaseIterable, Identifiable {
    case body, watch, detox
    var id: String { rawValue }
    var title: String {
        switch self {
        case .body: "Cuerpo"
        case .watch: "Watch"
        case .detox: "DetoxM"
        }
    }
}

struct HealthScreen: View {
    @State private var section: HealthSection = .body
    @Namespace private var ns

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(HealthSection.allCases) { s in
                    Button { withAnimation(.snappy) { section = s } } label: {
                        Text(s.title)
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .foregroundStyle(section == s ? Theme.onInverse : Theme.textSecondary)
                            .background {
                                if section == s {
                                    Capsule().fill(Theme.inverse).matchedGeometryEffect(id: "seg", in: ns)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("health.section.\(s.rawValue)")
                }
            }
            .padding(4)
            .background(Capsule().fill(Theme.card))
            .overlay(Capsule().strokeBorder(Theme.stroke))
            .padding(.horizontal, Theme.padding)
            .padding(.top, 6)
            .padding(.bottom, 6)
            .background(Theme.background)

            switch section {
            case .body: HealthBodyView()
            case .watch: WatchView()
            case .detox: DetoxView()
            }
        }
        .background(Theme.background.ignoresSafeArea())
    }
}

struct HealthBodyView: View {
    @EnvironmentObject var store: AppStore
    @State private var error: String?
    @State private var loading = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ScreenHeader(title: "Salud", subtitle: "Cómo está tu cuerpo hoy.",
                             eyebrow: store.data.healthLinked ? "App Salud · conectada" : "App Salud")
                if let h = store.health, let today = h.today {
                    readinessCard(h)
                    grid(h, today)
                    sleepChart(h)
                    stepsChart(h)
                    if store.data.healthLinked { workoutsToHealthCard }
                    footer(h)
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

    // MARK: Preparación

    private func readinessCard(_ h: HealthSnapshot) -> some View {
        let r = h.readiness(on: Date())
        let today = h.today!
        let hrvBase = h.baseline(\.hrv, before: Date())
        let rhrBase = h.baseline(\.restingHR, before: Date())
        return HStack(spacing: 18) {
            ZStack {
                SegmentedRing(progress: Double(r ?? 0) / 100, segments: 16, lineWidth: 8, showKnob: false)
                VStack(spacing: 0) {
                    Text(r.map(String.init) ?? "—")
                        .font(.system(size: 40, weight: .light).monospacedDigit())
                        .tracking(-1.2)
                    MonoLabel(text: "Preparación")
                }
            }
            .frame(width: 130, height: 130)
            VStack(alignment: .leading, spacing: 8) {
                Text(r.map(HealthSnapshot.readinessLabel) ?? "Sin datos suficientes")
                    .font(.system(size: 20, weight: .semibold))
                    .tracking(-0.4)
                factor("moon", Theme.sleep, today.sleepMinutes > 0
                       ? "Sueño \(today.sleepMinutes.hoursMinutes)" + (h.sleepScore(on: Date()).map { " · \($0)/100" } ?? "")
                       : "Sueño —")
                if let v = today.hrv, let b = hrvBase {
                    factor("waveform.path.ecg", Theme.positive, "VFC \(Int(v)) ms (\(signed(Int((v - b) / b * 100)))%)")
                }
                if let v = today.restingHR, let b = rhrBase {
                    factor("heart", Theme.heart, "Reposo \(Int(v)) lpm (\(signed(Int((v - b).rounded()))))")
                }
                if let warning = h.nightSignalWarning(on: Date()) {
                    factor("thermometer.medium", Theme.warning, warning)
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(18)
        .background(AuroraBackground(intensity: 0.45))
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.stroke))
        .accessibilityElement(children: .combine)
    }

    private func factor(_ icon: String, _ tint: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(tint).frame(width: 16)
            Text(text).lineLimit(1).minimumScaleFactor(0.8)
        }
        .font(.subheadline)
    }

    private func signed(_ v: Int) -> String { v > 0 ? "+\(v)" : "\(v)" }

    // MARK: Métricas

    private func grid(_ h: HealthSnapshot, _ today: HealthDay) -> some View {
        let rhrBase = h.baseline(\.restingHR, before: Date())
        let hrvBase = h.baseline(\.hrv, before: Date())
        let sleepAvg = avg(h.days.suffix(8).dropLast().map(\.sleepMinutes).filter { $0 > 0 })
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            HealthTile(icon: "moon", tint: Theme.sleep, label: "Sueño",
                       value: today.sleepMinutes > 0 ? today.sleepMinutes.hoursMinutes : "—",
                       delta: sleepAvg.map { "\(signed(today.sleepMinutes - Int($0)))m vs media" },
                       good: Double(today.sleepMinutes) >= (sleepAvg ?? 0))
            HealthTile(icon: "shoeprints.fill", tint: Theme.steps, label: "Pasos",
                       value: today.steps.formatted(),
                       delta: "objetivo \(store.data.stepGoal.formatted())",
                       good: today.steps >= store.data.stepGoal,
                       progress: Double(today.steps) / Double(max(1, store.data.stepGoal)))
            HealthTile(icon: "heart", tint: Theme.heart, label: "FC en reposo",
                       value: today.restingHR.map { "\(Int($0)) lpm" } ?? "—",
                       delta: today.restingHR.flatMap { v in rhrBase.map { "\(signed(Int((v - $0).rounded()))) vs media" } },
                       good: (today.restingHR ?? 0) <= (rhrBase ?? .infinity))
            HealthTile(icon: "waveform.path.ecg", tint: Theme.positive, label: "VFC",
                       value: today.hrv.map { "\(Int($0)) ms" } ?? "—",
                       delta: today.hrv.flatMap { v in hrvBase.map { "\(signed(Int((v - $0).rounded()))) vs media" } },
                       good: (today.hrv ?? 0) >= (hrvBase ?? 0))
            HealthTile(icon: "flame", tint: Theme.energy, label: "kcal activas",
                       value: today.activeKcal.formatted(), delta: nil, good: true)
            HealthTile(icon: "scalemass", tint: Theme.calendar, label: "Peso",
                       value: (h.weightKg ?? store.data.bodyWeights.last?.kg).map { String(format: "%.1f kg", $0) } ?? "—",
                       delta: h.weightDelta30.map { String(format: "%@%.1f kg · 30 d", $0 > 0 ? "+" : "", $0) },
                       good: true)
        }
    }

    private func avg(_ xs: [Int]) -> Double? { xs.isEmpty ? nil : Double(xs.reduce(0, +)) / Double(xs.count) }

    // MARK: Gráficas

    private func sleepChart(_ h: HealthSnapshot) -> some View {
        let days = Array(h.days.suffix(14))
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Sueño").font(Theme.Font.headline)
                Spacer()
                MonoLabel(text: "14 días · objetivo 8 h")
            }
            Chart {
                ForEach(days) { d in
                    BarMark(x: .value("Día", d.date, unit: .day), y: .value("Horas", Double(d.sleepMinutes) / 60))
                        .foregroundStyle(d.date.isSameDay(Date()) ? AnyShapeStyle(Theme.spectrum) : AnyShapeStyle(Theme.sleep.opacity(0.55)))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                }
                RuleMark(y: .value("Objetivo", 8))
                    .foregroundStyle(Theme.textTertiary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day, count: 3)) { _ in
                    AxisValueLabel(format: .dateTime.day(), centered: true).font(Theme.Font.label)
                }
            }
            .chartYAxis {
                AxisMarks(position: .trailing, values: [0, 4, 8]) { v in
                    AxisGridLine().foregroundStyle(Theme.stroke)
                    AxisValueLabel { if let x = v.as(Int.self) { Text("\(x)h").font(Theme.Font.label) } }
                }
            }
            .frame(height: 150)
        }
        .card()
    }

    private func stepsChart(_ h: HealthSnapshot) -> some View {
        let days = Array(h.days.suffix(7))
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Pasos").font(Theme.Font.headline)
                Spacer()
                MonoLabel(text: "media \(days.isEmpty ? 0 : days.map(\.steps).reduce(0, +) / days.count)")
            }
            Chart {
                ForEach(days) { d in
                    BarMark(x: .value("Día", d.date, unit: .day), y: .value("Pasos", d.steps), width: .ratio(0.55))
                        .foregroundStyle(d.steps >= store.data.stepGoal ? Theme.steps : Theme.steps.opacity(0.35))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                RuleMark(y: .value("Objetivo", store.data.stepGoal))
                    .foregroundStyle(Theme.textTertiary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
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
            .chartYAxis(.hidden)
            .frame(height: 130)
        }
        .card()
    }

    private func footer(_ h: HealthSnapshot) -> some View {
        VStack(spacing: 6) {
            Text("\(h.source) · actualizado a las \(h.updated.timeString)")
                .font(Theme.Font.mono)
            Text("La preparación es una estimación orientativa a partir de tu sueño, VFC y frecuencia en reposo. No es un dato médico.")
                .font(.caption2)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(Theme.textTertiary)
        .padding(.top, 4)
    }

    // MARK: Entrenos en Salud

    private var workoutsToHealthCard: some View {
        let pending = store.workoutsPendingHealth().count
        let saved = store.data.sessions.filter { $0.savedToHealth == true }.count
        return VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(
                get: { store.data.saveWorkoutsToHealth },
                set: { on in Task { error = await store.setSaveWorkoutsToHealth(on) } })) {
                Label("Guardar entrenos en Salud", systemImage: "figure.strengthtraining.traditional")
                    .font(.subheadline.weight(.semibold))
            }
            .tint(Theme.workout)
            .accessibilityIdentifier("health.saveWorkouts")
            Text(store.data.saveWorkoutsToHealth
                 ? "Cada entreno que terminas se guarda como «Fuerza tradicional» y cuenta en tus anillos."
                   + (saved > 0 ? (saved == 1 ? " 1 guardado." : " \(saved) guardados.") : "")
                   + (pending > 0 ? (pending == 1 ? " 1 pendiente" : " \(pending) pendientes")
                      + ": se reintenta al volver a abrir Salud." : "")
                 : "Los entrenos solo se guardan en Life OS.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .foregroundStyle(Theme.textPrimary)
        .card()
    }

    // MARK: Conectar

    private var connectCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: -8) {
                ForEach([("heart.fill", Theme.heart), ("moon.fill", Theme.sleep), ("shoeprints.fill", Theme.steps), ("flame.fill", Theme.energy)], id: \.0) { icon, tint in
                    Image(systemName: icon)
                        .font(.system(size: 18))
                        .foregroundStyle(tint)
                        .frame(width: 48, height: 48)
                        .background(Circle().fill(Theme.card))
                        .overlay(Circle().strokeBorder(Theme.stroke))
                }
            }
            Text("Conecta la app Salud")
                .font(.system(size: 24, weight: .semibold)).tracking(-0.6)
            Text("Life OS lee tu sueño, pasos, frecuencia cardiaca en reposo, variabilidad (VFC), calorías activas y peso para calcular tu preparación diaria y adaptar los entrenos. Si quieres, también guarda ahí tus entrenos. Nada sale de tu iPhone.")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
            PrimaryButton(title: loading ? "Conectando…" : "Conectar con Salud", systemImage: "heart.text.square") {
                loading = true
                Task {
                    error = await store.connectHealth()
                    loading = false
                }
            }
            SecondaryButton(title: "Ver con datos de ejemplo", systemImage: "wand.and.stars") {
                store.loadDemoHealth()
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(20)
        .background(AuroraBackground(intensity: 0.35))
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.stroke))
    }
}

struct HealthTile: View {
    let icon: String
    let tint: Color
    let label: String
    let value: String
    var delta: String?
    var good = true
    var progress: Double? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 15))
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(tint.opacity(0.14)))
                Spacer()
                if let progress {
                    ZStack {
                        Circle().stroke(Theme.fill, lineWidth: 4)
                        Circle().trim(from: 0, to: min(1, progress))
                            .stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: 26, height: 26)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.system(size: 22, weight: .semibold).monospacedDigit())
                    .tracking(-0.6)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
                if let delta {
                    Text(delta)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(good ? Theme.positive : Theme.energy)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(Theme.textPrimary)
        .card(padding: 14, radius: 22)
        .accessibilityElement(children: .combine)
    }
}
