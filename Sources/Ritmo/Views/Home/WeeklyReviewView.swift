import SwiftUI

// MARK: - Tarjeta en Inicio

/// El fin de semana (y el lunes) invita a revisar la semana; el resto de días muestra
/// la intención de la semana, o una fila discreta para abrir el resumen.
struct WeeklyCard: View {
    @EnvironmentObject var store: AppStore
    @State private var openWeek: Date?

    var body: some View {
        Group {
            if let week = store.weekToReview() {
                prompt(week)
            } else {
                compact
            }
        }
        .sheet(item: Binding(get: { openWeek.map(IdentifiedWeek.init) }, set: { openWeek = $0?.date })) {
            WeeklyReviewSheet(week: $0.date)
        }
    }

    private func prompt(_ week: Date) -> some View {
        let review = store.weeklyReview(for: week)
        return Button { openWeek = week } label: {
            HStack(spacing: 14) {
                IconBadge(systemName: "calendar.badge.checkmark", tint: Theme.habit, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    MonoLabel(text: "Revisión semanal · 2 min")
                    Text("Revisa tu semana")
                        .font(Theme.Font.headline)
                        .foregroundStyle(Theme.textPrimary)
                    Text(summaryLine(review))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Theme.textTertiary)
            }
            .card(padding: 14, radius: 20)
        }
        .pressable()
        .accessibilityIdentifier("home.weeklyReview")
    }

    private var compact: some View {
        let intention = store.weekNote(Date()).intention
        return Button { openWeek = Date().startOfWeek } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(intention.isEmpty ? "Tu semana" : "Intención de la semana", systemImage: "scope")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .fixedSize()
                    Spacer(minLength: 8)
                    Text(summaryLine(store.weeklyReview(for: Date())))
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Theme.textTertiary)
                }
                if !intention.isEmpty {
                    Text(intention)
                        .font(.system(.title3).weight(.medium))
                        .foregroundStyle(Theme.textPrimary)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .card()
        }
        .pressable()
        .accessibilityIdentifier("home.week")
    }

    private func summaryLine(_ r: WeeklyReview) -> String {
        var parts: [String] = []
        if let rate = r.habitRate { parts.append("Hábitos \(Int((rate * 100).rounded())) %") }
        parts.append("\(r.workouts)/\(r.workoutGoal) entrenos")
        return parts.joined(separator: " · ")
    }
}

private struct IdentifiedWeek: Identifiable {
    let date: Date
    var id: String { DayKey.of(date) }
}

// MARK: - Hoja de revisión

struct WeeklyReviewSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let week: Date

    @State private var wentWell = ""
    @State private var toChange = ""
    @State private var nextIntention = ""
    @FocusState private var focused: String?

    private var nextWeek: Date { week.startOfWeek.adding(days: 7) }

    var body: some View {
        let r = store.weeklyReview(for: week)
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header(r)
                    Text(store.weeklyInsight(r))
                        .font(.body)
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    metrics(r)
                    if !r.habits.isEmpty { habits(r) }
                    InsightsCard(limit: 5)
                    reflection
                    PrimaryButton(title: "Guardar revisión", systemImage: "checkmark") {
                        store.saveWeeklyReview(week: week, wentWell: wentWell, toChange: toChange,
                                               nextIntention: nextIntention.trimmingCharacters(in: .whitespacesAndNewlines))
                        store.show("Revisión guardada", icon: "calendar.badge.checkmark")
                        dismiss()
                    }
                    .accessibilityIdentifier("weekly.save")
                }
                .padding(Theme.padding)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: focused) { _, id in
                guard let id else { return }
                withAnimation { proxy.scrollTo(id, anchor: .center) }
            }
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Listo") { focused = nil }.fontWeight(.semibold)
                }
            }
        }
        .onAppear {
            let note = store.weekNote(week)
            wentWell = note.wentWell
            toChange = note.toChange
            nextIntention = store.weekNote(nextWeek).intention
        }
    }

    private func header(_ r: WeeklyReview) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            MonoLabel(text: "Revisión semanal")
            Text(r.weekStart.isSameDay(Date().startOfWeek) ? "Tu semana" : "La semana pasada")
                .font(Theme.Font.largeTitle)
                .tracking(-0.8)
                .foregroundStyle(Theme.textPrimary)
            Text(r.rangeText + (r.daysElapsed < 7 ? " · \(r.daysElapsed) de 7 días" : ""))
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func metrics(_ r: WeeklyReview) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            WeekMetric(label: "Hábitos", icon: "checkmark.seal.fill", tint: Theme.habit,
                       value: r.habitRate.map { "\(Int(($0 * 100).rounded())) %" } ?? "—",
                       delta: r.habitRateDelta.map { delta(Int(($0 * 100).rounded()), unit: " pts") })
            WeekMetric(label: "Entrenos", icon: "dumbbell.fill", tint: Theme.workout,
                       value: "\(r.workouts)/\(r.workoutGoal)",
                       delta: delta(r.workoutsDelta, unit: ""))
            WeekMetric(label: "Sueño medio", icon: "moon.fill", tint: Theme.habit,
                       value: r.avgSleep?.hoursMinutes ?? "—",
                       delta: r.sleepDelta.map { delta($0, unit: " min") })
            if r.avgSleepScore != nil || r.trackedNights > 0 {
                WeekMetric(label: "Calidad del sueño", icon: "bed.double.fill", tint: Theme.sleep,
                           value: r.avgSleepScore.map { "\($0)/100" } ?? "—",
                           delta: r.sleepScoreDelta.map { delta($0, unit: " pts") })
                WeekMetric(label: "Noches regulares", icon: "clock.fill", tint: Theme.sleep,
                           value: "\(r.regularNights)/\(r.trackedNights)",
                           delta: nil)
            }
            if r.avgRestingHR != nil {
                WeekMetric(label: "Pulso en reposo", icon: "heart.fill", tint: Theme.heart,
                           value: r.avgRestingHR.map { "\($0) lpm" } ?? "—",
                           delta: r.restingHRDelta.map { delta($0, unit: " lpm", lowerIsBetter: true) })
            }
            WeekMetric(label: "Móvil al día", icon: "iphone", tint: Theme.reminder,
                       value: r.avgPhone?.usageText ?? "—",
                       delta: r.phoneDelta.map { delta($0 / 60, unit: " min", lowerIsBetter: true) })
            WeekMetric(label: "Foco", icon: "scope", tint: Theme.info,
                       value: "\(r.focusMinutes) min", delta: nil)
            WeekMetric(label: "Recordatorios", icon: "checkmark.circle.fill", tint: Theme.reminder,
                       value: "\(r.remindersDone) hechos", delta: nil)
        }
    }

    private func habits(_ r: WeeklyReview) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Hábitos").font(Theme.Font.section).foregroundStyle(Theme.textPrimary)
            ForEach(r.habits.filter { $0.due > 0 }) { h in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: h.habit.icon).foregroundStyle(Theme.palette[h.habit.colorIndex % Theme.palette.count])
                        Text(h.habit.name).font(.subheadline.weight(.medium)).foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Text("\(h.done)/\(h.due)").font(Theme.Font.mono).foregroundStyle(Theme.textSecondary)
                    }
                    SegmentedBar(progress: h.rate, segments: max(1, h.due),
                                 tint: Theme.palette[h.habit.colorIndex % Theme.palette.count])
                }
            }
        }
        .card()
    }

    private var reflection: some View {
        VStack(alignment: .leading, spacing: 16) {
            ReflectionField(title: "¿Qué ha ido bien?", text: $wentWell, placeholder: "Lo que quieres repetir…", id: "weekly.wentWell", focus: $focused)
            ReflectionField(title: "¿Qué cambiarías?", text: $toChange, placeholder: "Una cosa que harías distinta…", id: "weekly.toChange", focus: $focused)
            ReflectionField(title: "Intención para la semana del \(nextWeek.formatted("dMMM"))",
                            text: $nextIntention, placeholder: "Una frase que te guíe la próxima semana…",
                            id: "weekly.intention", focus: $focused)
        }
        .card()
    }

    private func delta(_ value: Int, unit: String, lowerIsBetter: Bool = false) -> WeekMetric.Delta {
        let good = lowerIsBetter ? value < 0 : value > 0
        if value == 0 { return .init(text: "Igual que la anterior", tint: Theme.textTertiary) }
        return .init(text: "\(value > 0 ? "+" : "")\(value)\(unit) vs anterior", tint: value == 0 ? Theme.textTertiary : (good ? Theme.positive : Theme.warning))
    }
}

private struct WeekMetric: View {
    struct Delta { var text: String; var tint: Color }
    let label: String
    let icon: String
    let tint: Color
    let value: String
    let delta: Delta?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10, weight: .bold)).foregroundStyle(tint)
                MonoLabel(text: label).lineLimit(1).minimumScaleFactor(0.8)
            }
            Text(value)
                .font(.system(.title3).weight(.semibold).monospacedDigit())
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(delta?.text ?? " ")
                .font(.caption.weight(.medium))
                .foregroundStyle(delta?.tint ?? .clear)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.stroke))
        .accessibilityElement(children: .combine)
    }
}

private struct ReflectionField: View {
    let title: String
    @Binding var text: String
    let placeholder: String
    let id: String
    var focus: FocusState<String?>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            TextField(placeholder, text: $text, axis: .vertical)
                .font(.body)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1...4)
                .accessibilityIdentifier(id)
                .focused(focus, equals: id)
        }
        .id(id)
    }
}
