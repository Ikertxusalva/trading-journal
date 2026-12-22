import SwiftUI

struct HomeView: View {
    @EnvironmentObject var store: AppStore
    @Binding var tab: AppTab
    @Binding var quickAdd: QuickAdd?
    @State private var selectedDate = Date()
    @State private var intention = ""
    @State private var showFocus = false
    @State private var showSettings = false
    @State private var showReminders = false
    @State private var waterTaps = 0

    private var isToday: Bool { selectedDate.isSameDay(Date()) }

    var body: some View {
        let summary = store.summary(for: selectedDate)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                topBar
                captureBar
                SyncPauseCard()
                SyncConflictCard()
                dayCard(summary)
                habitStrip
                agendaSection
                if isToday, let next = store.nextUp() {
                    NextUpCard(item: next)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
                WeeklyCard()
                InsightsCard()
                remindersCard
                intentionCard
            }
            .padding(.horizontal, Theme.padding)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .animation(.snappy, value: selectedDate)
        }
        .scrollIndicators(.hidden)
        .background { ZStack(alignment: .top) { Theme.background; ConcentricBackground() }.ignoresSafeArea() }
        .refreshable { store.rollOverReminders() }
        .onAppear { intention = store.day(selectedDate).intention }
        .onChange(of: selectedDate) { _, d in intention = store.day(d).intention }
        .sheet(isPresented: $showFocus) { FocusTimerView() }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showReminders) {
            NavigationStack {
                RemindersScreen()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { showReminders = false } }
                    }
            }
        }
        .sensoryFeedback(.increase, trigger: waterTaps)
    }

    // MARK: Cabecera

    private var greeting: String {
        let h = Calendar.app.component(.hour, from: Date())
        let base = h < 6 ? "Buenas noches" : h < 13 ? "Buenos días" : (h < 21 ? "Buenas tardes" : "Buenas noches")
        return store.data.userName.isEmpty ? base : "\(base), \(store.data.userName)"
    }

    private var topBar: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Date().formatted("EEEEdMMMM").sentenceCased)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                Text(greeting)
                    .font(Theme.Font.title)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer()
            Button { showFocus = true } label: {
                Image(systemName: "timer")
                    .font(.system(size: 17, weight: .medium))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.fill))
            }
            .accessibilityLabel("Temporizador de foco")
            Button { showSettings = true } label: {
                Text(store.data.userName.isEmpty ? "R" : String(store.data.userName.prefix(1)).uppercased())
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Theme.onInverse)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.accent))
            }
            .accessibilityLabel("Ajustes")
        }
        .foregroundStyle(Theme.textPrimary)
    }

    private var captureBar: some View {
        Button { quickAdd = .capture } label: {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .foregroundStyle(Theme.habit)
                Text("¿Qué tienes en mente?")
                    .foregroundStyle(Theme.textTertiary)
                Spacer()
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.textPrimary)
            }
            .font(.body)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Capsule().fill(Theme.card))
            .overlay(Capsule().strokeBorder(Theme.stroke))
        }
        .pressable()
        .accessibilityLabel("Añadir algo rápido")
    }

    // MARK: Progreso

    /// Calendario de la semana y progreso del día en una sola tarjeta aurora.
    private func dayCard(_ s: AppStore.DaySummary) -> some View {
        VStack(spacing: 16) {
            DateHeaderCard(selectedDate: $selectedDate, remaining: s.remaining, framed: false)
            Rectangle().fill(Theme.stroke).frame(height: 1)
            progressContent(s)
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(16)
        .background(AuroraBackground(intensity: 0.8))
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.stroke))
    }

    private func progressContent(_ s: AppStore.DaySummary) -> some View {
        VStack(spacing: 16) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    MonoLabel(text: isToday ? "Progreso de hoy" : selectedDate.formatted("EEEEd"))
                    HStack(spacing: 6) {
                        StatusDot(color: s.remaining == 0 ? Theme.positive : Theme.warning)
                        Text(s.remaining == 0 ? "Al día" : "\(s.remaining) pendientes")
                            .font(.subheadline.weight(.medium))
                    }
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Capsule().fill(.ultraThinMaterial))
                    .overlay(Capsule().strokeBorder(Theme.stroke))
                    Text(s.remaining == 0
                         ? (s.progress > 0 ? "Todo hecho. Buen trabajo." : "Nada pendiente.")
                         : "Una cosa a la vez. Vas por buen camino.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                ZStack {
                    Circle().fill(.ultraThinMaterial)
                    SegmentedRing(progress: s.progress, segments: 14, lineWidth: 7, showKnob: false)
                        .padding(10)
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        Text("\(Int((s.progress * 100).rounded()))")
                            .font(.system(size: 34, weight: .light).monospacedDigit())
                            .tracking(-1)
                            .contentTransition(.numericText())
                        Text("%").font(.system(size: 15, weight: .medium))
                    }
                }
                .frame(width: 124, height: 124)
            }

            HStack(spacing: 10) {
                MetricPill(value: "\(s.habitsDone)/\(s.habitsTotal)", label: "hábitos", icon: "checkmark.seal.fill", tint: Theme.habit) {
                    tab = .routines
                }
                MetricPill(value: "\(s.water)/\(store.data.waterGoal)", label: "agua", icon: "drop.fill", tint: Theme.calendar) {
                    store.updateDay(selectedDate) { $0.water += 1 }
                    waterTaps += 1
                }
                .contextMenu {
                    Button { store.updateDay(selectedDate) { $0.water = max(0, $0.water - 1) } } label: {
                        Label("Quitar un vaso", systemImage: "minus")
                    }
                }
                MetricPill(value: "\(s.focus)", label: "min foco", icon: "scope", tint: Theme.reminder) {
                    showFocus = true
                }
            }
        }
    }

    // MARK: Hábitos rápidos

    @ViewBuilder
    private var habitStrip: some View {
        let due = store.data.habits.filter { store.isHabitDue($0, on: selectedDate) }
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Hábitos", trailing: "Ver todos") { tab = .routines }
            if due.isEmpty {
                DashedEmptyState(text: "Sin hábitos para este día", systemImage: "checkmark.seal",
                                 height: 120, actionTitle: "Crear hábito") { quickAdd = .habit }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(due) { habit in
                            HabitBubble(habit: habit, date: selectedDate)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    // MARK: Agenda

    private var agendaSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Agenda", trailing: "Calendario") { tab = .calendar }
            let items = store.agenda(on: selectedDate)
            if items.isEmpty {
                DashedEmptyState(text: "Nada programado. Día libre.", systemImage: "sun.max",
                                 height: 120, actionTitle: "Añadir algo") { quickAdd = .capture }
            } else {
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        AgendaRow(item: item)
                        if item.id != items.last?.id {
                            Divider().overlay(Theme.stroke).padding(.leading, 28)
                        }
                    }
                }
                .card(padding: 6)
            }
        }
    }

    private var remindersCard: some View {
        let pending = store.data.reminders.filter { !$0.isDone }
        let inbox = pending.filter { $0.bucket == .inbox }.count
        return Button { showReminders = true } label: {
            HStack(spacing: 14) {
                IconBadge(systemName: "bell.badge.fill", tint: Theme.reminder, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Recordatorios").font(Theme.Font.headline)
                    Text(inbox > 0 ? "\(pending.count) pendientes · \(inbox) por ordenar" : "\(pending.count) pendientes")
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                if inbox > 0 {
                    Text("\(inbox)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.onInverse)
                        .frame(minWidth: 22, minHeight: 22)
                        .background(Circle().fill(Theme.reminder))
                }
                Image(systemName: "chevron.right").foregroundStyle(Theme.textTertiary)
            }
            .foregroundStyle(Theme.textPrimary)
            .card(padding: 14, radius: 20)
        }
        .pressable()
    }

    private var intentionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Intención del día", systemImage: "sparkle")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
            TextField("Una frase para guiar tu día…", text: $intention, axis: .vertical)
                .font(.system(.title3).weight(.medium))
                .foregroundStyle(Theme.textPrimary)
                .onChange(of: intention) { _, value in
                    store.updateDay(selectedDate) { $0.intention = value }
                }
        }
        .card()
    }
}

// MARK: - Tarjeta de fecha (fondo aurora, como Entreno)

struct DateHeaderCard: View {
    @Binding var selectedDate: Date
    let remaining: Int
    /// `false` cuando va dentro de otra tarjeta (Inicio): sin fondo ni borde propios.
    var framed = true
    @State private var weekOffset = 0
    @EnvironmentObject var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(Date().startOfWeek.adding(days: weekOffset * 7).formatted("MMMMyyyy").sentenceCased)
                    .font(Theme.Font.headline)
                Spacer()
                if !selectedDate.isSameDay(Date()) || weekOffset != 0 {
                    Button("Hoy") {
                        withAnimation(.snappy) { selectedDate = Date(); weekOffset = 0 }
                    }
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(.ultraThinMaterial))
                    .overlay(Capsule().strokeBorder(Theme.stroke))
                }
            }

            HStack(spacing: 5) {
                ForEach(0..<7, id: \.self) { i in
                    let day = Date().startOfWeek.adding(days: weekOffset * 7 + i)
                    let isSel = day.isSameDay(selectedDate)
                    Button {
                        withAnimation(.snappy) { selectedDate = day }
                    } label: {
                        VStack(spacing: 5) {
                            Text(day.formatted("EEE").prefix(3).sentenceCased)
                                .font(.system(size: 11, weight: .medium))
                                .opacity(0.7)
                            Text(day.formatted("d"))
                                .font(.system(size: 17, weight: .semibold))
                            Circle()
                                .fill(store.hasActivity(on: day) ? (isSel ? Theme.onInverse : Theme.textPrimary) : Color.clear)
                                .frame(width: 4, height: 4)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .foregroundStyle(isSel ? Theme.onInverse : Theme.textPrimary)
                        .background {
                            let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
                            if isSel {
                                shape.fill(Theme.inverse)
                            } else {
                                shape.fill(.ultraThinMaterial)
                                    .overlay(shape.strokeBorder(day.isSameDay(Date()) ? Theme.textPrimary.opacity(0.35) : Theme.stroke))
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(day.formatted("EEEEdMMMM"))
                    .accessibilityAddTraits(isSel ? .isSelected : [])
                }
            }
            .gesture(
                DragGesture(minimumDistance: 25).onEnded { v in
                    withAnimation(.snappy) { weekOffset += v.translation.width < 0 ? 1 : -1 }
                }
            )
        }
        .foregroundStyle(Theme.textPrimary)
        .modifier(AuroraFrame(enabled: framed))
    }
}

private struct AuroraFrame: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled {
            content
                .padding(16)
                .background(AuroraBackground(intensity: 0.8))
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Theme.stroke))
        } else {
            content
        }
    }
}

// MARK: - A continuación

struct NextUpCard: View {
    let item: AgendaItem

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let minutes = Int(((item.time ?? context.date).timeIntervalSince(context.date)) / 60)
            HStack(spacing: 14) {
                IconBadge(systemName: item.icon, tint: Theme.color(item.colorIndex), size: 44, filled: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("A continuación")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                    Text(item.title)
                        .font(Theme.Font.headline)
                        .lineLimit(1)
                    if let t = item.time {
                        Text(t.isSameDay(Date()) ? "Hoy a las \(t.timeString)" : "Mañana a las \(t.timeString)")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer()
                VStack(spacing: 0) {
                    Text(minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(max(0, minutes)) min")
                        .font(.system(.headline).monospacedDigit())
                        .contentTransition(.numericText())
                    Text("faltan").font(.caption2).foregroundStyle(Theme.textSecondary)
                }
            }
            .foregroundStyle(Theme.textPrimary)
            .card(padding: 14, radius: 20)
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Componentes reutilizables

struct MetricPill: View {
    let value: String
    let label: String
    let icon: String
    var tint: Color = Theme.textSecondary
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: icon)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(tint)
                    MonoLabel(text: label)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Text(value)
                    .font(.system(.title3).weight(.semibold).monospacedDigit())
                    .tracking(-0.5)
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .foregroundStyle(Theme.textPrimary)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.cardHighlight))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.stroke))
        }
        .pressable()
        .accessibilityElement(children: .combine)
    }
}

/// Se mantiene `StatTile` para las pantallas que lo usan.
struct StatTile: View {
    let value: String
    let label: String
    let icon: String
    var tint: Color = Theme.textSecondary
    var action: () -> Void

    var body: some View {
        MetricPill(value: value, label: label, icon: icon, tint: tint, action: action)
    }
}

/// Burbuja de hábito: toca para completar, el anillo muestra el progreso.
struct HabitBubble: View {
    @EnvironmentObject var store: AppStore
    let habit: Habit
    var date = Date()
    @State private var taps = 0

    var body: some View {
        let value = store.habitValue(habit, on: date)
        let done = value >= habit.target
        let color = Theme.color(habit.colorIndex)
        Button {
            withAnimation(.spring) { store.bumpHabit(habit, on: date, by: habit.kind == .minutes ? 5 : 1) }
            taps += 1
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    Circle().fill(done ? color : Theme.card)
                    ProgressRing(progress: Double(value) / Double(max(1, habit.target)), lineWidth: 4, color: color)
                    Image(systemName: done ? "checkmark" : habit.icon)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(done ? Theme.onInverse : color)
                        .contentTransition(.symbolEffect(.replace))
                }
                .frame(width: 64, height: 64)
                Text(habit.name)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(width: 76, height: 32, alignment: .top)
            }
        }
        .buttonStyle(.plain)
        .sensoryFeedback(trigger: taps) { _, _ in
            store.data.hapticsEnabled ? (done ? .success : .impact(weight: .light)) : nil
        }
        .accessibilityLabel(habit.name)
        .accessibilityValue(done ? "Completado" : "\(value) de \(habit.target)")
        .accessibilityHint("Toca para marcar")
    }
}

// MARK: - Línea temporal del día

struct DayTimeline: View {
    let items: [AgendaItem]

    private var timed: [AgendaItem] { items.filter { $0.time != nil } }

    private func position(_ date: Date, width: CGFloat) -> CGFloat {
        let c = Calendar.app
        let minutes = Double(c.component(.hour, from: date) * 60 + c.component(.minute, from: date))
        let start = 6.0 * 60, end = 24.0 * 60
        return CGFloat((min(max(minutes, start), end) - start) / (end - start)) * width
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Tu día")
                .font(Theme.Font.headline)
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.fill).frame(height: 3)
                    Capsule().fill(Theme.inverse).frame(width: position(Date(), width: w), height: 3)
                    ForEach(timed) { item in
                        Circle()
                            .strokeBorder(Theme.color(item.colorIndex), lineWidth: 2.5)
                            .background(Circle().fill(item.done ? Theme.color(item.colorIndex) : Theme.card))
                            .frame(width: 13, height: 13)
                            .offset(x: position(item.time!, width: w) - 6.5)
                    }
                    Circle().fill(Theme.inverse).frame(width: 15, height: 15)
                        .overlay(Circle().strokeBorder(Theme.card, lineWidth: 3))
                        .offset(x: position(Date(), width: w) - 7.5)
                }
                .frame(height: 20)
            }
            .frame(height: 20)
            HStack {
                ForEach(["6", "9", "12", "15", "18", "21"], id: \.self) { label in
                    Text("\(label):00").frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(Theme.textTertiary)
        }
        .foregroundStyle(Theme.textPrimary)
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tu día: \(timed.count) cosas con hora")
    }
}

struct AgendaRow: View {
    let item: AgendaItem

    private var timeLabel: String {
        guard let start = item.time else { return "Todo el día" }
        if let end = item.end { return "\(start.timeString) – \(end.timeString)" }
        return start.timeString
    }

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Theme.color(item.colorIndex))
                .frame(width: 4, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(.subheadline).weight(.medium))
                    .strikethrough(item.done)
                    .foregroundStyle(item.done ? Theme.textTertiary : Theme.textPrimary)
                Text(timeLabel)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Image(systemName: item.done ? "checkmark.circle.fill" : item.icon)
                .foregroundStyle(item.done ? Theme.accent : Theme.textTertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Fila completa de hábito (pantalla Rutina): anillo, racha y botones +/−.
struct HabitRow: View {
    @EnvironmentObject var store: AppStore
    let habit: Habit
    var date = Date()
    @State private var taps = 0

    var body: some View {
        let value = store.habitValue(habit, on: date)
        let done = value >= habit.target
        let color = Theme.color(habit.colorIndex)
        let streak = store.habitStreak(habit)
        HStack(spacing: 14) {
            ZStack {
                ProgressRing(progress: Double(value) / Double(max(1, habit.target)), lineWidth: 4, color: color)
                Image(systemName: habit.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(color)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text(habit.name).font(.system(.body).weight(.semibold))
                HStack(spacing: 8) {
                    if habit.kind != .check {
                        Text("\(value)/\(habit.target)\(habit.kind == .minutes ? " min" : "")")
                            .contentTransition(.numericText())
                    }
                    if streak > 0 {
                        Label("\(streak) \(streak == 1 ? "día" : "días")", systemImage: "flame.fill")
                            .foregroundStyle(Theme.reminder)
                    } else if habit.kind == .check {
                        Text(done ? "Hecho hoy" : "Pendiente")
                    }
                }
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            if habit.kind != .check && value > 0 {
                Button { store.bumpHabit(habit, on: date, by: -(habit.kind == .minutes ? 5 : 1)) } label: {
                    Image(systemName: "minus").frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.fill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Restar")
            }
            Button {
                withAnimation(.spring) {
                    store.bumpHabit(habit, on: date, by: habit.kind == .minutes ? 5 : 1)
                }
                taps += 1
            } label: {
                Image(systemName: habit.kind == .check ? (done ? "checkmark" : "circle") : "plus")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(done ? Theme.onInverse : Theme.textPrimary)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(done ? color : Theme.fill))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(habit.kind == .check ? (done ? "Desmarcar" : "Marcar como hecho") : "Sumar")
        }
        .foregroundStyle(Theme.textPrimary)
        .card(padding: 14, radius: 20)
        .sensoryFeedback(trigger: taps) { _, _ in
            store.data.hapticsEnabled ? (done ? .success : .impact(weight: .light)) : nil
        }
    }
}

// MARK: - Temporizador de foco

struct FocusTimerView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var length = 25
    @State private var endDate: Date?
    @State private var startedAt: Date?
    @State private var finished = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let remaining = max(0, (endDate ?? context.date.addingTimeInterval(Double(length * 60))).timeIntervalSince(context.date))
                    ZStack {
                        SegmentedRing(progress: endDate == nil ? 1 : remaining / Double(length * 60),
                                      segments: 30, lineWidth: 12, showKnob: endDate != nil)
                            .accessibilityHidden(true) // el reloj de abajo ya dice el tiempo restante
                        VStack(spacing: 4) {
                            Text(remaining.clock)
                                .font(.system(size: 56, weight: .light))
                                .monospacedDigit()
                                .contentTransition(.numericText(countsDown: true))
                            Text(endDate == nil ? "listo para empezar" : "concentrado")
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .frame(width: 260, height: 260)
                    .onChange(of: remaining <= 0) { _, done in
                        if done && endDate != nil { complete() }
                    }
                }
                .padding(.top, 10)

                if endDate == nil {
                    HStack(spacing: 8) {
                        ForEach([15, 25, 45, 60, 90], id: \.self) { m in
                            Button { length = m } label: {
                                Chip(title: "\(m) min", selected: length == m)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    PrimaryButton(title: "Empezar", systemImage: "play.fill") {
                        startedAt = Date()
                        endDate = Date().addingTimeInterval(Double(length * 60))
                        NotificationService.scheduleTimer(seconds: length * 60, title: "Sesión de foco completada",
                                                          body: "Buen trabajo. Tómate un respiro.",
                                                          id: NotificationService.focusID)
                        #if canImport(ActivityKit)
                        if let startedAt, let endDate {
                            LiveActivities.show(.focus, LiveActivities.focusState(start: startedAt, end: endDate))
                        }
                        #endif
                    }
                } else {
                    SecondaryButton(title: "Terminar ahora", systemImage: "stop.fill") { complete() }
                }
                let today = store.day(Date()).focusMinutes
                VStack(spacing: 6) {
                    SpectrumBar(progress: Double(today) / Double(max(1, store.data.focusGoal)), label: "Objetivo de foco de hoy")
                        .accessibilityHidden(true) // el texto de abajo ya lo dice
                    Text("Hoy: \(today) de \(store.data.focusGoal) min de foco")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
            }
            .padding(24)
            .background(AuroraBackground(intensity: 0.45).ignoresSafeArea())
            .navigationTitle("Foco")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
            }
            .sensoryFeedback(.success, trigger: finished)
            .interactiveDismissDisabled(endDate != nil)
        }
    }

    private func complete() {
        if let startedAt {
            let minutes = Int(Date().timeIntervalSince(startedAt) / 60)
            store.updateDay(Date()) { $0.focusMinutes += max(0, minutes) }
            if minutes > 0 { store.show("+\(minutes) min de foco", icon: "scope") }
        }
        NotificationService.cancelTimer(id: NotificationService.focusID)
        #if canImport(ActivityKit)
        LiveActivities.show(.focus, nil)
        #endif
        endDate = nil
        startedAt = nil
        finished += 1
    }
}
