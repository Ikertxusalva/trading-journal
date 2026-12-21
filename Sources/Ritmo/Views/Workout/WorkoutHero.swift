import SwiftUI
import Charts

// MARK: - Portada del entreno

/// Cabecera con fondo aurora, saludo, anillo de preparación y métricas rápidas.
struct WorkoutHero: View {
    @EnvironmentObject var store: AppStore
    var onLibrary: () -> Void
    var onWeight: () -> Void
    var onReport: () -> Void
    var onFreeWorkout: () -> Void = {}
    var onNewRoutine: () -> Void = {}
    var onPlans: () -> Void = {}

    private var greeting: String {
        let h = Calendar.app.component(.hour, from: Date())
        let base = h < 14 ? "Buenos días" : (h < 21 ? "Buenas tardes" : "Buenas noches")
        return store.data.userName.isEmpty ? base : "\(base),\n\(store.data.userName)"
    }

    var body: some View {
        let readiness = store.readinessToday()
        let weekDone = store.workoutsThisWeek()
        let goal = max(1, store.data.weeklyWorkoutGoal)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 15, weight: .bold))
                Text("Entreno").font(.system(size: 18, weight: .semibold)).tracking(-0.4)
                Spacer()
                heroButton("books.vertical", label: "Biblioteca de ejercicios", action: onLibrary)
                heroButton("scalemass", label: "Peso corporal", action: onWeight)
                createMenu
            }
            Spacer(minLength: 70)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(Date().formatted("EEEEdMMMM").sentenceCased)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                    Text(greeting)
                        .font(.system(size: 28, weight: .semibold))
                        .tracking(-0.8)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    Button(action: onReport) {
                        HStack(spacing: 6) {
                            StatusDot(color: readiness.map { $0 >= 60 ? Theme.positive : Theme.warning } ?? Theme.positive)
                            Text(readiness.map(HealthSnapshot.readinessLabel) ?? "Tu semana: \(weekDone)/\(goal)")
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1).minimumScaleFactor(0.7)
                            Image(systemName: "chevron.right").font(.caption2.weight(.bold))
                        }
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Capsule().fill(.ultraThinMaterial))
                        .overlay(Capsule().strokeBorder(Theme.stroke))
                    }
                    .foregroundStyle(Theme.textPrimary)
                }
                Spacer(minLength: 8)
                ZStack {
                    Circle().fill(.ultraThinMaterial)
                    SegmentedRing(progress: readiness.map { Double($0) / 100 } ?? Double(weekDone) / Double(goal),
                                  segments: 14, lineWidth: 7, showKnob: false)
                        .padding(10)
                    VStack(spacing: 0) {
                        Text(readiness.map(String.init) ?? "\(weekDone)/\(goal)")
                            .font(.system(size: 34, weight: .light).monospacedDigit())
                            .tracking(-1)
                            .contentTransition(.numericText())
                        MonoLabel(text: readiness == nil ? "Entrenos" : "Preparación", color: Theme.textPrimary.opacity(0.7))
                    }
                }
                .frame(width: 128, height: 128)
                .accessibilityElement(children: .combine)
            }
            .padding(.bottom, 16)
            chips
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(18)
        .frame(minHeight: 380)
        .background(AuroraBackground())
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(Theme.stroke))
    }

    @ViewBuilder
    private var chips: some View {
        if let h = store.health, let today = h.today {
            HStack(spacing: 8) {
                MetricChip(icon: "moon", value: today.sleepMinutes > 0 ? today.sleepMinutes.hoursMinutes : "—", label: "Sueño", tint: Theme.sleep)
                MetricChip(icon: "heart", value: today.restingHR.map { "\(Int($0)) lpm" } ?? "—", label: "Reposo", tint: Theme.heart)
                MetricChip(icon: "shoeprints.fill", value: today.steps.formatted(), label: "Pasos", tint: Theme.steps)
            }
        } else {
            HStack(spacing: 8) {
                MetricChip(icon: "calendar", value: "\(store.workoutsThisWeek())", label: "Esta semana", tint: Theme.workout)
                MetricChip(icon: "flame", value: "\(store.workoutStreakWeeks()) sem", label: "Racha", tint: Theme.energy)
                MetricChip(icon: "scalemass", value: store.data.bodyWeights.last.map { String(format: "%.1f kg", $0.kg) } ?? "—",
                           label: "Peso", tint: Theme.steps)
            }
        }
    }

    /// Botón + para crear: entreno libre, rutina nueva o plan de inicio.
    private var createMenu: some View {
        Menu {
            Button(action: onFreeWorkout) {
                Label(store.activeSession == nil ? "Empezar entreno libre" : "Abrir entreno en curso",
                      systemImage: "play.fill")
            }
            Button(action: onNewRoutine) { Label("Nueva rutina", systemImage: "list.bullet.rectangle") }
            Button(action: onPlans) { Label("Elegir un plan de inicio", systemImage: "sparkles") }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.onInverse)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Theme.inverse))
        }
        .accessibilityLabel("Crear entreno o rutina")
        .accessibilityIdentifier("workout.create")
    }

    private func heroButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 40, height: 40)
                .background(Circle().fill(.ultraThinMaterial))
                .overlay(Circle().strokeBorder(Theme.stroke))
        }
        .foregroundStyle(Theme.textPrimary)
        .accessibilityLabel(label)
    }
}

// MARK: - Siguiente entreno

struct NextWorkoutCard: View {
    @EnvironmentObject var store: AppStore
    var onStart: (WorkoutTemplate?) -> Void
    var onRepeat: () -> Void

    private var next: WorkoutTemplate? {
        store.data.templates.first { $0.weekdays.contains(Date().weekday) }
            ?? (1...6).lazy.compactMap { off in
                store.data.templates.first { $0.weekdays.contains(Date().adding(days: off).weekday) }
            }.first
            ?? store.data.templates.first
    }

    var body: some View {
        let t = next
        let isToday = t.map { $0.weekdays.contains(Date().weekday) } ?? false
        let active = store.activeSession
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(Theme.steps)
                    .frame(width: 54, height: 54)
                    .background(Circle().fill(Theme.steps.opacity(0.12)))
                VStack(alignment: .leading, spacing: 4) {
                    MonoLabel(text: active != nil ? "En curso" : (isToday ? "Toca hoy" : (t == nil ? "Entreno libre" : "Próximo")))
                    Text(active?.name ?? t?.name ?? "Entreno libre")
                        .font(.system(size: 20, weight: .semibold))
                        .tracking(-0.4)
                        .lineLimit(1)
                    Text(details(t))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                CircleButton(systemImage: active != nil ? "arrow.right" : "play.fill", filled: true, size: 56,
                             label: active != nil ? "Continuar entreno" : "Empezar entreno") {
                    onStart(t)
                }
            }
            if active == nil, let last = store.data.sessions.max(by: { $0.start < $1.start }) {
                Divider().overlay(Theme.stroke)
                Button(action: onRepeat) {
                    HStack {
                        Image(systemName: "arrow.counterclockwise")
                        Text("Repetir último: \(last.name)")
                        Spacer()
                        Text(last.start.formatted("EEEd").sentenceCased)
                            .font(Theme.Font.mono)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .font(.subheadline.weight(.medium))
                }
                .foregroundStyle(Theme.textPrimary)
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .card(padding: 18, radius: 26)
    }

    private func details(_ t: WorkoutTemplate?) -> String {
        if let a = store.activeSession {
            return "\(a.completedSets) series hechas · \(Int(a.volume)) kg"
        }
        guard let t else { return "Elige ejercicios sobre la marcha" }
        let sets = t.exercises.reduce(0) { $0 + $1.sets }
        let minutes = t.exercises.reduce(0) { $0 + $1.sets * (45 + $1.restSeconds) } / 60
        let ups = t.exercises.filter { store.overloadSuggestion(for: $0.exerciseID, targetReps: $0.reps) != nil }.count
        var s = "\(minutes) min · \(t.exercises.count) ejercicios · \(sets) series"
        if ups > 0 { s += " · ↑\(ups)" }
        return s
    }
}

// MARK: - Resumen semanal compacto

struct WeekSummaryCard: View {
    @EnvironmentObject var store: AppStore
    var onOpen: () -> Void

    var body: some View {
        let r = store.report(.week)
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.title).font(.headline)
                        Text(r.metricName).font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    if let d = r.delta { DeltaPill(delta: d, unit: r.metricUnit) }
                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.textTertiary)
                }
                HStack(alignment: .bottom, spacing: 14) {
                    BigNumber(value: r.average, decimals: 0, suffix: r.metricUnit, size: 38)
                    Spacer(minLength: 0)
                    HStack(alignment: .bottom, spacing: 5) {
                        let maxV = max(1, r.bars.map(\.value).max() ?? 1)
                        ForEach(r.bars) { b in
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(b.isCurrent ? AnyShapeStyle(Theme.spectrum) : AnyShapeStyle(Theme.fillStrong))
                                .frame(width: 12, height: max(6, 46 * b.value / maxV))
                        }
                    }
                    .frame(height: 46, alignment: .bottom)
                }
            }
            .foregroundStyle(Theme.textPrimary)
            .card()
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(r.title): \(r.metricName) \(Int(r.average)). Abrir informe")
    }
}

struct DeltaPill: View {
    let delta: Double
    var unit: String = ""
    var suffix = "vs anterior"
    /// Si subir es malo (p. ej. frecuencia en reposo), se invierte el color.
    var higherIsBetter = true

    var body: some View {
        let good = (delta >= 0) == higherIsBetter
        HStack(spacing: 4) {
            Image(systemName: delta >= 0 ? "arrow.up.right" : "arrow.down.right")
                .font(.system(size: 10, weight: .bold))
            Text("\(delta >= 0 ? "+" : "")\(Int(delta.rounded()))\(unit.isEmpty ? "" : " \(unit)") \(suffix)")
                .font(.caption.weight(.medium))
                .lineLimit(1)
        }
        .foregroundStyle(good ? Theme.positive : Theme.danger)
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(Capsule().fill((good ? Theme.positive : Theme.danger).opacity(0.12)))
    }
}

// MARK: - Informe "Tu semana"

struct WeekReportView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var period: ReportPeriod = .week
    @Namespace private var ns

    var body: some View {
        let r = store.report(period)
        ZStack(alignment: .bottom) {
            Theme.background.ignoresSafeArea()
            AuroraBackground(intensity: 0.35)
                .frame(height: 320)
                .frame(maxHeight: .infinity, alignment: .top)
                .ignoresSafeArea()
            ScrollView {
                VStack(spacing: 18) {
                    header(r)
                    periodPicker
                    chartCard(r)
                    tiles(r)
                    coachCard(r)
                }
                .padding(.horizontal, Theme.padding)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
        }
        .animation(.snappy, value: period)
    }

    private func header(_ r: PeriodReport) -> some View {
        ZStack {
            VStack(spacing: 4) {
                Text(r.title).font(.system(size: 28, weight: .semibold)).tracking(-0.8)
                Text(r.subtitle).font(.subheadline).foregroundStyle(Theme.textSecondary)
            }
            HStack {
                CircleButton(systemImage: "chevron.left", size: 46, label: "Cerrar") { dismiss() }
                Spacer()
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(.top, 12)
    }

    private var periodPicker: some View {
        HStack(spacing: 4) {
            ForEach(ReportPeriod.allCases) { p in
                Button { period = p } label: {
                    Text(p.title)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 20).padding(.vertical, 10)
                        .foregroundStyle(period == p ? Theme.onInverse : Theme.textSecondary)
                        .background {
                            if period == p {
                                Capsule().fill(Theme.inverse).matchedGeometryEffect(id: "period", in: ns)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Theme.card))
        .overlay(Capsule().strokeBorder(Theme.stroke))
    }

    private func chartCard(_ r: PeriodReport) -> some View {
        let maxV = max(1, (r.bars.map(\.value) + [r.average]).max() ?? 1) * 1.15
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                Text(r.metricName).font(.subheadline).foregroundStyle(Theme.textSecondary)
                Spacer()
                if let d = r.delta { DeltaPill(delta: d, unit: r.metricUnit) }
            }
            BigNumber(value: r.average, decimals: 0, suffix: r.metricUnit, size: 54)
            GeometryReader { geo in
                let n = CGFloat(max(1, r.bars.count))
                let spacing: CGFloat = r.bars.count > 8 ? 5 : 10
                let w = (geo.size.width - spacing * (n - 1)) / n
                let h = geo.size.height - 26
                ZStack(alignment: .topLeading) {
                    HStack(alignment: .bottom, spacing: spacing) {
                        ForEach(r.bars) { b in
                            VStack(spacing: 8) {
                                ZStack(alignment: .bottom) {
                                    RoundedRectangle(cornerRadius: min(16, w / 2), style: .continuous)
                                        .fill(Theme.fill)
                                    RoundedRectangle(cornerRadius: min(16, w / 2), style: .continuous)
                                        .fill(b.isCurrent ? AnyShapeStyle(Theme.spectrum) : AnyShapeStyle(Theme.fillStrong))
                                        .frame(height: max(8, h * b.value / maxV))
                                        .overlay(alignment: .top) {
                                            if b.isCurrent && b.value > 0 {
                                                Text("\(Int(b.value))")
                                                    .font(.caption.weight(.bold).monospacedDigit())
                                                    .foregroundStyle(Theme.onInverse)
                                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                                    .background(Capsule().fill(Theme.inverse))
                                                    .fixedSize()
                                                    .offset(y: -30)
                                            }
                                        }
                                }
                                .frame(height: h)
                                Text(b.label)
                                    .font(.caption.weight(b.isCurrent ? .bold : .regular))
                                    .foregroundStyle(b.isCurrent ? Theme.textPrimary : Theme.textSecondary)
                                    .frame(height: 18)
                            }
                            .frame(width: w)
                        }
                    }
                    // Línea de media
                    let y = h - h * r.average / maxV
                    Path { p in p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: geo.size.width, y: y)) }
                        .stroke(Theme.textTertiary, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    Text("media").font(Theme.Font.label).foregroundStyle(Theme.textSecondary)
                        .offset(x: 2, y: y - 16)
                }
            }
            .frame(height: 230)
            .padding(.top, 34)
            .animation(.spring(response: 0.5, dampingFraction: 0.85), value: r.bars)
        }
        .foregroundStyle(Theme.textPrimary)
        .card(padding: 20, radius: 28)
    }

    private func tiles(_ r: PeriodReport) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ReportTile(icon: "dumbbell", tint: Theme.heart, value: "\(r.workouts) / \(r.workoutGoal)", label: "Entrenos",
                       delta: r.workoutsDelta == 0 ? nil : "\(r.workoutsDelta > 0 ? "+" : "")\(r.workoutsDelta)",
                       good: r.workoutsDelta >= 0)
            ReportTile(icon: "scalemass", tint: Theme.steps,
                       value: r.weightDelta.map { String(format: "%@%.1f kg", $0 > 0 ? "+" : "", $0) } ?? "—",
                       label: "Peso del periodo", delta: nil, good: true)
            ReportTile(icon: "moon", tint: Theme.sleep, value: r.avgSleep?.hoursMinutes ?? "—", label: "Sueño medio",
                       delta: r.sleepDelta.map { "\($0 >= 0 ? "+" : "")\($0)m" }, good: (r.sleepDelta ?? 0) >= 0)
            ReportTile(icon: "flame", tint: Theme.energy, value: r.avgKcal.map { $0.formatted() } ?? "—", label: "kcal activas",
                       delta: r.kcalDelta.map { "\($0 >= 0 ? "+" : "")\($0)" }, good: (r.kcalDelta ?? 0) >= 0)
        }
    }

    private func coachCard(_ r: PeriodReport) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Capsule().fill(Color.white.opacity(0.25)).frame(width: 36, height: 4).frame(maxWidth: .infinity)
            HStack(spacing: 12) {
                Circle().fill(AngularGradient(colors: Theme.spectrumColors + [Theme.spectrumColors[0]], center: .center))
                    .frame(width: 44, height: 44)
                    .blur(radius: 0.5)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Coach Life OS").font(.headline)
                    Text("Resumen del periodo").font(.subheadline).foregroundStyle(.white.opacity(0.6))
                }
            }
            Text(store.coachInsight(r))
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color(white: 0.04)))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Color.white.opacity(0.08)))
    }
}

struct ReportTile: View {
    let icon: String
    let tint: Color
    let value: String
    let label: String
    var delta: String?
    var good = true

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 17))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(Circle().fill(tint.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        valueText.fixedSize()
                        deltaText
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        valueText.minimumScaleFactor(0.7)
                        deltaText
                    }
                }
                Text(label)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.textPrimary)
        .card(padding: 12, radius: 24)
        .accessibilityElement(children: .combine)
    }

    private var valueText: some View {
        Text(value)
            .font(.system(size: 19, weight: .semibold).monospacedDigit())
            .lineLimit(1)
    }

    @ViewBuilder private var deltaText: some View {
        if let delta {
            Text(delta)
                .font(.caption.weight(.semibold))
                .foregroundStyle(good ? Theme.positive : Theme.energy)
                .lineLimit(1).fixedSize()
        }
    }
}
