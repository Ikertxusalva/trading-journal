import SwiftUI

struct HomeView: View {
    @EnvironmentObject var store: AppStore
    @Binding var tab: AppTab
    @State private var selectedDate = Date()
    @State private var intention = ""
    @State private var showFocus = false
    @State private var showName = false
    @State private var showReminders = false

    var body: some View {
        let summary = store.summary(for: selectedDate)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                topBar
                DateHeaderCard(selectedDate: $selectedDate, remaining: summary.remaining, name: store.data.userName)
                todayRing(summary)
                statTiles(summary)
                DayTimeline(items: store.agenda(on: selectedDate))
                intentionCard
                agendaSection
                remindersCard
                habitsSection
            }
            .padding(.horizontal, Theme.padding)
            .padding(.top, 8)
        }
        .scrollIndicators(.hidden)
        .onAppear { intention = store.day(selectedDate).intention }
        .onChange(of: selectedDate) { _, d in intention = store.day(d).intention }
        .sheet(isPresented: $showFocus) { FocusTimerView() }
        .sheet(isPresented: $showReminders) {
            NavigationStack {
                RemindersScreen()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { showReminders = false } }
                    }
            }
        }
        .alert("¿Cómo te llamas?", isPresented: $showName) {
            TextField("Nombre", text: $store.data.userName)
            Button("Guardar") {}
        }
    }

    private var topBar: some View {
        HStack {
            Text("ritmo")
                .font(.system(size: 20, weight: .bold, design: .rounded))
            Spacer()
            Button { showFocus = true } label: {
                Image(systemName: "timer")
                    .font(.system(size: 17, weight: .medium))
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            Button { showName = true } label: {
                Text(String(store.data.userName.prefix(1)).uppercased().isEmpty ? "R" : String(store.data.userName.prefix(1)).uppercased())
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.black)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.accent))
            }
        }
        .foregroundStyle(.white)
    }

    private func todayRing(_ s: AppStore.DaySummary) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 6) {
                Text(selectedDate.isSameDay(Date()) ? "Hoy, hasta ahora" : selectedDate.formatted("EEEEdMMMM").capitalized)
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                Text(s.remaining == 0 ? "Todo hecho. Disfruta del día." : "\(s.remaining) cosas pendientes. Una a una.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            ZStack {
                ProgressRing(progress: s.progress, lineWidth: 9, color: .white)
                VStack(spacing: 0) {
                    Text("\(Int(s.progress * 100))%")
                        .font(.system(size: 22, weight: .semibold, design: .rounded))
                    Text("\(s.remaining) quedan")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(width: 96, height: 96)
        }
        .card()
    }

    private func statTiles(_ s: AppStore.DaySummary) -> some View {
        HStack(spacing: 10) {
            StatTile(value: "\(s.habitsDone)/\(s.habitsTotal)", label: "hábitos", icon: "checkmark.seal") {
                tab = .routines
            }
            StatTile(value: "\(s.water)/\(store.data.waterGoal)", label: "agua", icon: "drop") {
                store.updateDay(selectedDate) { $0.water += 1 }
            }
            StatTile(value: "\(s.focus)", label: "min foco", icon: "scope") {
                showFocus = true
            }
        }
    }

    private var intentionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Intención", systemImage: "sparkle")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
            TextField("Una frase para guiar tu día…", text: $intention, axis: .vertical)
                .font(.system(size: 17, weight: .medium, design: .rounded))
                .onSubmit { save() }
                .onChange(of: intention) { _, _ in save() }
        }
        .card()
    }

    private func save() {
        store.updateDay(selectedDate) { $0.intention = intention }
    }

    private var agendaSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Agenda", trailing: "Ver calendario") { tab = .calendar }
            let items = store.agenda(on: selectedDate)
            if items.isEmpty {
                DashedEmptyState(text: "Nada programado. Día libre.", height: 110)
            } else {
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        AgendaRow(item: item)
                        if item.id != items.last?.id { Divider().overlay(Theme.stroke) }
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
                Image(systemName: "bell.badge.fill")
                    .foregroundStyle(.black)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.reminder))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Recordatorios").font(.headline)
                    Text(inbox > 0 ? "\(pending.count) pendientes · \(inbox) por ordenar" : "\(pending.count) pendientes")
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.textTertiary)
            }
            .foregroundStyle(.white)
            .card(padding: 14, radius: 20)
        }
        .pressable()
    }

    private var habitsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Hábitos", trailing: "Gestionar") { tab = .routines }
            let due = store.data.habits.filter { store.isHabitDue($0, on: selectedDate) }
            if due.isEmpty {
                DashedEmptyState(text: "Aún no tienes hábitos para hoy", height: 110)
            } else {
                VStack(spacing: 10) {
                    ForEach(due) { habit in
                        HabitRow(habit: habit, date: selectedDate)
                    }
                }
            }
        }
        .padding(.bottom, 20)
    }
}

// MARK: - Cabecera con la fecha (invertida, como en la referencia)

struct DateHeaderCard: View {
    @Binding var selectedDate: Date
    let remaining: Int
    let name: String
    @State private var weekOffset = 0

    private var greeting: String {
        let h = Calendar.app.component(.hour, from: Date())
        let base = h < 13 ? "Buenos días" : (h < 21 ? "Buenas tardes" : "Buenas noches")
        return name.isEmpty ? base : "\(base), \(name)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 14) {
                Text(selectedDate.formatted("d"))
                    .font(.system(size: 64, weight: .light, design: .rounded))
                    .monospacedDigit()
                VStack(alignment: .leading, spacing: 3) {
                    Text(selectedDate.formatted("EEEEdMMMM").capitalized)
                        .font(.caption)
                        .foregroundStyle(Color.black.opacity(0.55))
                    Text(greeting)
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                    Text(remaining == 0 ? "Nada pendiente." : "\(remaining) cosas por hacer. Una a una.")
                        .font(.caption)
                        .foregroundStyle(Color.black.opacity(0.55))
                }
            }

            HStack(spacing: 6) {
                Button { weekOffset -= 1 } label: { Image(systemName: "chevron.left") }
                    .foregroundStyle(Color.black.opacity(0.5))
                ForEach(0..<7, id: \.self) { i in
                    let day = Date().startOfWeek.adding(days: weekOffset * 7 + i)
                    let isSel = day.isSameDay(selectedDate)
                    Button {
                        withAnimation(.snappy) { selectedDate = day }
                    } label: {
                        VStack(spacing: 4) {
                            Text(day.formatted("EEE").prefix(3).capitalized)
                                .font(.system(size: 10, weight: .medium))
                            Text(day.formatted("d"))
                                .font(.system(size: 15, weight: .semibold, design: .rounded))
                            Circle()
                                .fill(day.isSameDay(Date()) ? (isSel ? Color.white : Color.black) : Color.clear)
                                .frame(width: 4, height: 4)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .foregroundStyle(isSel ? Color.white : Color.black)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(isSel ? Color.black : Color.black.opacity(0.06))
                        )
                    }
                    .buttonStyle(.plain)
                }
                Button { weekOffset += 1 } label: { Image(systemName: "chevron.right") }
                    .foregroundStyle(Color.black.opacity(0.5))
            }
            .font(.caption.weight(.bold))
        }
        .foregroundStyle(.black)
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(LinearGradient(colors: [.white, Color(white: 0.88)], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
    }
}

struct StatTile: View {
    let value: String
    let label: String
    let icon: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                Text(value)
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(label)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white)
            .card(padding: 14, radius: 18)
        }
        .pressable()
    }
}

// MARK: - Línea temporal del día

struct DayTimeline: View {
    let items: [AgendaItem]

    private var timed: [AgendaItem] { items.filter { $0.time != nil } }

    private func position(_ date: Date, width: CGFloat) -> CGFloat {
        let c = Calendar.app
        let minutes = Double(c.component(.hour, from: date) * 60 + c.component(.minute, from: date))
        let start = 6.0 * 60, end = 23.0 * 60
        return CGFloat((min(max(minutes, start), end) - start) / (end - start)) * width
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Tu día")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                Spacer()
                if let next = timed.first(where: { ($0.time ?? .distantPast) > Date() }) {
                    Text("Siguiente: \(next.title) a las \(next.time!.timeString)")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
            }
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.1)).frame(height: 2)
                    Capsule().fill(Color.white).frame(width: position(Date(), width: w), height: 2)
                    ForEach(timed) { item in
                        Circle()
                            .strokeBorder(Theme.color(item.colorIndex), lineWidth: 2)
                            .background(Circle().fill(item.done ? Theme.color(item.colorIndex) : Theme.card))
                            .frame(width: 11, height: 11)
                            .offset(x: position(item.time!, width: w) - 5.5)
                    }
                    Circle().fill(.white).frame(width: 15, height: 15)
                        .shadow(color: .white.opacity(0.5), radius: 6)
                        .offset(x: position(Date(), width: w) - 7.5)
                }
                .frame(height: 20)
            }
            .frame(height: 20)
            HStack {
                ForEach(["6am", "9am", "12pm", "3pm", "6pm", "9pm"], id: \.self) { label in
                    Text(label).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .font(.caption2)
            .foregroundStyle(Theme.textTertiary)
        }
        .card()
    }
}

// MARK: - Filas reutilizables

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
                .frame(width: 4, height: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.system(size: 15, weight: .medium))
                    .strikethrough(item.done)
                    .foregroundStyle(item.done ? Theme.textTertiary : .white)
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
    }
}

struct HabitRow: View {
    @EnvironmentObject var store: AppStore
    let habit: Habit
    var date = Date()

    var body: some View {
        let value = store.habitValue(habit, on: date)
        let done = value >= habit.target
        let color = Theme.color(habit.colorIndex)
        HStack(spacing: 14) {
            ZStack {
                ProgressRing(progress: Double(value) / Double(max(1, habit.target)), lineWidth: 4, color: color)
                Image(systemName: habit.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(color)
            }
            .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 2) {
                Text(habit.name).font(.system(size: 16, weight: .semibold))
                HStack(spacing: 6) {
                    if habit.kind != .check {
                        Text("\(value)/\(habit.target)\(habit.kind == .minutes ? " min" : "")")
                    }
                    let streak = store.habitStreak(habit)
                    if streak > 0 {
                        Label("\(streak)", systemImage: "flame.fill")
                            .foregroundStyle(Theme.reminder)
                    }
                }
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            if habit.kind != .check {
                Button { store.bumpHabit(habit, on: date, by: -(habit.kind == .minutes ? 5 : 1)) } label: {
                    Image(systemName: "minus").frame(width: 32, height: 32)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
            Button {
                withAnimation(.spring) {
                    store.bumpHabit(habit, on: date, by: habit.kind == .minutes ? 5 : 1)
                }
            } label: {
                Image(systemName: habit.kind == .check ? (done ? "checkmark" : "circle") : "plus")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(done ? .black : .white)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(done ? color : Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
        .card(padding: 14, radius: 20)
    }
}

// MARK: - Temporizador de foco

struct FocusTimerView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var length = 25
    @State private var endDate: Date?
    @State private var startedAt: Date?

    var body: some View {
        NavigationStack {
            VStack(spacing: 30) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let remaining = max(0, (endDate ?? context.date.addingTimeInterval(Double(length * 60))).timeIntervalSince(context.date))
                    ZStack {
                        ProgressRing(progress: endDate == nil ? 1 : remaining / Double(length * 60), lineWidth: 12, color: Theme.habit)
                        Text(remaining.clock)
                            .font(.system(size: 54, weight: .light, design: .rounded))
                            .monospacedDigit()
                    }
                    .frame(width: 250, height: 250)
                    .onChange(of: remaining <= 0) { _, finished in
                        if finished && endDate != nil { complete() }
                    }
                }
                if endDate == nil {
                    Picker("Duración", selection: $length) {
                        ForEach([15, 25, 45, 60, 90], id: \.self) { Text("\($0) min").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    PrimaryButton(title: "Empezar foco", systemImage: "play.fill", tint: Theme.habit) {
                        startedAt = Date()
                        endDate = Date().addingTimeInterval(Double(length * 60))
                        NotificationService.scheduleTimer(seconds: length * 60, title: "Sesión de foco completada",
                                                          body: "Buen trabajo. Tómate un respiro.")
                    }
                } else {
                    PrimaryButton(title: "Terminar", systemImage: "stop.fill") { complete() }
                }
                Text("Hoy llevas \(store.day(Date()).focusMinutes) min de foco")
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
            }
            .padding(24)
            .navigationTitle("Foco")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
            }
        }
        .presentationDetents([.large])
    }

    private func complete() {
        if let startedAt {
            let minutes = Int(Date().timeIntervalSince(startedAt) / 60)
            store.updateDay(Date()) { $0.focusMinutes += max(0, minutes) }
        }
        NotificationService.cancelRest()
        endDate = nil
        startedAt = nil
    }
}
