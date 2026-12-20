import SwiftUI

/// Rutinas, hábitos y retos. Diseño basado en la captura de referencia:
/// fondo de círculos concéntricos, dos accesos grandes, rutinas activas y cuadrícula de retos.
struct HabitsScreen: View {
    @EnvironmentObject var store: AppStore
    @State private var creatingRoutine = false
    @State private var showScheduled = false
    @State private var openRoutine: DailyRoutine?
    @State private var editingHabit: Habit?
    @State private var creatingHabit = false
    @State private var challengeLength: ChallengeLength?

    private var activeRoutines: [DailyRoutine] {
        store.data.routines.filter { $0.isActive }
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            ConcentricBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    HStack(spacing: 14) {
                        BigActionCard(title: "Crear Rutina", icon: "plus") { creatingRoutine = true }
                        BigActionCard(title: "Programadas", icon: "calendar") { showScheduled = true }
                    }

                    VStack(alignment: .leading, spacing: 16) {
                        SectionHeader(title: "Rutinas activas")
                        if activeRoutines.isEmpty {
                            DashedEmptyState(text: "Ahora mismo no hay rutinas activas")
                        } else {
                            ForEach(activeRoutines) { r in
                                RoutineCard(routine: r) { openRoutine = r }
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 16) {
                        SectionHeader(title: "Retos")
                        challengeGrid
                    }

                    VStack(alignment: .leading, spacing: 16) {
                        SectionHeader(title: "Hábitos", trailing: "Nuevo") { creatingHabit = true }
                        if store.data.habits.isEmpty {
                            DashedEmptyState(text: "Crea tu primer hábito", height: 120)
                        } else {
                            ForEach(store.data.habits) { habit in
                                HabitRow(habit: habit)
                                    .contextMenu {
                                        Button { editingHabit = habit } label: { Label("Editar", systemImage: "pencil") }
                                        Button(role: .destructive) { store.delete(habit) } label: { Label("Eliminar", systemImage: "trash") }
                                    }
                            }
                            HabitHeatmap()
                        }
                    }
                }
                .padding(.horizontal, Theme.padding)
                .padding(.top, 12)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
        }
        .sheet(isPresented: $creatingRoutine) { RoutineEditor(routine: nil) }
        .sheet(isPresented: $showScheduled) { ScheduledRoutinesSheet() }
        .sheet(item: $openRoutine) { RoutineRunView(routineID: $0.id) }
        .sheet(item: $editingHabit) { HabitEditor(habit: $0) }
        .sheet(isPresented: $creatingHabit) { HabitEditor(habit: nil) }
        .sheet(item: $challengeLength) { ChallengeSheet(length: $0) }
        .sensoryFeedback(.impact(weight: .medium), trigger: challengeLength)
    }

    private var challengeGrid: some View {
        let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
        return VStack(spacing: 14) {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach([ChallengeLength.h24, .h48, .d7, .d30]) { len in
                    ChallengeCard(length: len) { challengeLength = len }
                }
            }
            ChallengeCard(length: .d21) { challengeLength = .d21 }
            ChallengeCard(length: .d66) { challengeLength = .d66 }
        }
    }
}

struct BigActionCard: View {
    let title: String
    let icon: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .light))
                    .frame(height: 30, alignment: .leading)
                Text(title)
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(Theme.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 26)
            .padding(.horizontal, 22)
            .background(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.cardHighlight, Theme.card], startPoint: .top, endPoint: .bottom))
            )
        }
        .pressable()
    }
}

struct ChallengeCard: View {
    @EnvironmentObject var store: AppStore
    let length: ChallengeLength
    var action: () -> Void

    var body: some View {
        let active = store.activeChallenge(length)
        Button(action: action) {
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 10) {
                    LaurelTitle(text: length.title)
                    if let active {
                        ProgressView(value: active.progress)
                            .tint(Theme.accent)
                            .frame(maxWidth: 140)
                        Text("\(active.completedDays.count)/\(length.days) días")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 118)

                if active != nil {
                    Text("Activo")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Capsule().fill(Theme.accent.opacity(0.15)))
                        .padding(12)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.cardHighlight, Theme.card], startPoint: .top, endPoint: .bottom))
            )
        }
        .pressable()
    }
}

// MARK: - Rutinas

struct RoutineCard: View {
    @EnvironmentObject var store: AppStore
    let routine: DailyRoutine
    var onOpen: () -> Void

    var body: some View {
        let progress = store.routineProgress(routine, on: Date())
        let dueToday = routine.weekdays.contains(Date().weekday)
        Button(action: onOpen) {
            HStack(spacing: 14) {
                ZStack {
                    ProgressRing(progress: progress, lineWidth: 4, color: Theme.color(routine.colorIndex))
                    Image(systemName: routine.icon).foregroundStyle(Theme.color(routine.colorIndex))
                }
                .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text(routine.name).font(.headline)
                    Text("\(routine.time.timeString) · \(routine.steps.count) pasos · \(routine.steps.reduce(0) { $0 + $1.minutes }) min")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                    if !dueToday {
                        Text("Hoy no toca").font(.caption2).foregroundStyle(Theme.textTertiary)
                    }
                }
                Spacer()
                Image(systemName: progress >= 1 ? "checkmark.circle.fill" : "play.circle.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(progress >= 1 ? Theme.accent : Theme.textPrimary)
            }
            .foregroundStyle(Theme.textPrimary)
            .card(padding: 16)
        }
        .pressable()
    }
}

/// Ejecutar una rutina: lista de pasos marcables.
struct RoutineRunView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let routineID: UUID
    @State private var editing = false

    var body: some View {
        NavigationStack {
            if let routine = store.data.routines.first(where: { $0.id == routineID }) {
                let doneSet = routine.log[DayKey.of(Date())] ?? []
                ScrollView {
                    VStack(spacing: 20) {
                        ZStack {
                            ProgressRing(progress: store.routineProgress(routine, on: Date()), lineWidth: 12,
                                         color: Theme.color(routine.colorIndex))
                            VStack {
                                Image(systemName: routine.icon).font(.largeTitle)
                                Text("\(doneSet.count)/\(routine.steps.count)").font(.title2.weight(.semibold))
                            }
                        }
                        .frame(width: 170, height: 170)
                        .padding(.top, 10)

                        VStack(spacing: 0) {
                            ForEach(routine.steps) { step in
                                let done = doneSet.contains(step.id)
                                Button {
                                    withAnimation(.spring) { store.toggleStep(step, in: routine) }
                                } label: {
                                    HStack {
                                        Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                            .font(.title3)
                                            .foregroundStyle(done ? Theme.color(routine.colorIndex) : Theme.textTertiary)
                                        Text(step.title).strikethrough(done)
                                        Spacer()
                                        Text("\(step.minutes) min").font(.caption).foregroundStyle(Theme.textSecondary)
                                    }
                                    .foregroundStyle(Theme.textPrimary)
                                    .padding(14)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .card(padding: 4)

                        Button(routine.isActive ? "Pausar rutina" : "Activar rutina") {
                            var r = routine
                            r.isActive.toggle()
                            store.upsert(r)
                        }
                        .foregroundStyle(Theme.textSecondary)
                    }
                    .padding(20)
                }
                .background(Theme.background)
                .navigationTitle(routine.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
                    ToolbarItem(placement: .primaryAction) { Button("Editar") { editing = true } }
                }
                .sheet(isPresented: $editing) { RoutineEditor(routine: routine) }
            } else {
                Text("Rutina eliminada").onAppear { dismiss() }
            }
        }
    }
}

struct ScheduledRoutinesSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var editing: DailyRoutine?

    var body: some View {
        NavigationStack {
            List {
                if store.data.routines.isEmpty {
                    Text("No hay rutinas creadas").foregroundStyle(Theme.textSecondary)
                }
                ForEach(Weekdays.ordered, id: \.self) { wd in
                    let list = store.data.routines.filter { $0.weekdays.contains(wd) }
                        .sorted { $0.time.timeString < $1.time.timeString }
                    if !list.isEmpty {
                        Section(Weekdays.name(wd)) {
                            ForEach(list) { r in
                                Button { editing = r } label: {
                                    HStack {
                                        Image(systemName: r.icon).foregroundStyle(Theme.color(r.colorIndex))
                                        Text(r.name)
                                        Spacer()
                                        Text(r.time.timeString).foregroundStyle(Theme.textSecondary)
                                        if !r.isActive {
                                            Image(systemName: "pause.circle").foregroundStyle(Theme.textTertiary)
                                        }
                                    }
                                }
                                .foregroundStyle(Theme.textPrimary)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Programadas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
            .sheet(item: $editing) { RoutineEditor(routine: $0) }
        }
    }
}

struct RoutineEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let isNew: Bool
    @State private var draft: DailyRoutine
    @State private var newStep = ""

    static let icons = ["sunrise.fill", "sun.max.fill", "moon.stars.fill", "bed.double.fill", "book.fill",
                        "figure.walk", "leaf.fill", "cup.and.saucer.fill", "brain.head.profile", "sparkles"]

    init(routine: DailyRoutine?) {
        isNew = routine == nil
        let seven = Calendar.app.date(bySettingHour: 7, minute: 0, second: 0, of: Date()) ?? Date()
        _draft = State(initialValue: routine ?? DailyRoutine(name: "", time: seven))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre (p. ej. Rutina de noche)", text: $draft.name)
                        .font(.title3.weight(.semibold))
                    DatePicker("Hora", selection: $draft.time, displayedComponents: .hourAndMinute)
                    WeekdayPicker(selection: $draft.weekdays)
                    Toggle("Activa", isOn: $draft.isActive)
                    Toggle("Notificación", isOn: $draft.notify)
                }
                Section("Icono y color") {
                    IconPickerRow(icons: Self.icons, selection: $draft.icon, color: Theme.color(draft.colorIndex))
                    ColorPickerRow(selection: $draft.colorIndex)
                }
                Section("Pasos") {
                    ForEach($draft.steps) { $step in
                        HStack {
                            TextField("Paso", text: $step.title)
                            Stepper("\(step.minutes) min", value: $step.minutes, in: 1...180)
                                .fixedSize()
                        }
                    }
                    .onDelete { draft.steps.remove(atOffsets: $0) }
                    .onMove { draft.steps.move(fromOffsets: $0, toOffset: $1) }
                    HStack {
                        TextField("Añadir paso", text: $newStep)
                            .onSubmit(addStep)
                        Button(action: addStep) { Image(systemName: "plus.circle.fill") }
                            .disabled(newStep.isEmpty)
                    }
                }
                if !isNew {
                    Section {
                        Button("Eliminar rutina", role: .destructive) {
                            store.delete(draft)
                            dismiss()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(isNew ? "Nueva rutina" : "Editar rutina")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        addStep()
                        store.upsert(draft)
                        dismiss()
                    }
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func addStep() {
        let t = newStep.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        draft.steps.append(RoutineStep(title: t))
        newStep = ""
    }
}

// MARK: - Hábitos

struct HabitEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let isNew: Bool
    @State private var draft: Habit
    @State private var remind: Bool

    static let icons = ["checkmark.circle", "drop.fill", "book.fill", "leaf.fill", "figure.run", "bed.double.fill",
                        "fork.knife", "pills.fill", "pencil", "music.note", "iphone.slash", "heart.fill"]

    init(habit: Habit?) {
        isNew = habit == nil
        _draft = State(initialValue: habit ?? Habit(name: ""))
        _remind = State(initialValue: habit?.reminderTime != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre del hábito", text: $draft.name)
                        .font(.title3.weight(.semibold))
                    Picker("Tipo", selection: $draft.kind) {
                        ForEach(HabitKind.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if draft.kind != .check {
                        Stepper("Objetivo: \(draft.target)\(draft.kind == .minutes ? " min" : "")",
                                value: $draft.target, in: 1...600, step: draft.kind == .minutes ? 5 : 1)
                    }
                    WeekdayPicker(selection: $draft.weekdays)
                }
                Section("Icono y color") {
                    IconPickerRow(icons: Self.icons, selection: $draft.icon, color: Theme.color(draft.colorIndex))
                    ColorPickerRow(selection: $draft.colorIndex)
                }
                Section("Recordatorio") {
                    Toggle("Recordármelo", isOn: $remind)
                    if remind {
                        DatePicker("Hora", selection: Binding(
                            get: { draft.reminderTime ?? Calendar.app.date(bySettingHour: 20, minute: 0, second: 0, of: Date())! },
                            set: { draft.reminderTime = $0 }
                        ), displayedComponents: .hourAndMinute)
                    }
                }
                if !isNew {
                    Section {
                        LabeledContent("Racha actual", value: "\(store.habitStreak(draft)) días")
                        Button("Eliminar hábito", role: .destructive) {
                            store.delete(draft)
                            dismiss()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(isNew ? "Nuevo hábito" : "Editar hábito")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: draft.kind) { _, kind in
                if kind == .check { draft.target = 1 }
                if kind == .minutes && draft.target < 5 { draft.target = 10 }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        if remind {
                            if draft.reminderTime == nil {
                                draft.reminderTime = Calendar.app.date(bySettingHour: 20, minute: 0, second: 0, of: Date())
                            }
                        } else {
                            draft.reminderTime = nil
                        }
                        store.upsert(draft)
                        dismiss()
                    }
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty || draft.weekdays.isEmpty)
                }
            }
        }
    }
}

/// Mapa de calor de las últimas 15 semanas: proporción de hábitos cumplidos por día.
struct HabitHeatmap: View {
    @EnvironmentObject var store: AppStore
    private let weeks = 15

    var body: some View {
        let start = Date().startOfWeek.adding(days: -7 * (weeks - 1))
        VStack(alignment: .leading, spacing: 10) {
            Text("Constancia").font(.headline)
            HStack(alignment: .top, spacing: 4) {
                ForEach(0..<weeks, id: \.self) { w in
                    VStack(spacing: 4) {
                        ForEach(0..<7, id: \.self) { d in
                            let day = start.adding(days: w * 7 + d)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(color(for: day))
                                .frame(width: 16, height: 16)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .card()
    }

    private func color(for day: Date) -> Color {
        if day > Date() { return Theme.fill.opacity(0.5) }
        let due = store.data.habits.filter { store.isHabitDue($0, on: day) && $0.createdAt.startOfDay <= day }
        guard !due.isEmpty else { return Theme.fill }
        let ratio = Double(due.filter { store.habitValue($0, on: day) >= $0.target }.count) / Double(due.count)
        return ratio == 0 ? Theme.fill : Theme.habit.opacity(0.25 + 0.75 * ratio)
    }
}

// MARK: - Retos

struct ChallengeSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let length: ChallengeLength
    @State private var title = ""
    @State private var rules: [String] = ["Sin redes sociales", "Entrenar 30 min", "Leer 10 páginas"]
    @State private var newRule = ""
    @State private var dayTaps = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    LaurelTitle(text: length.title)
                        .scaleEffect(1.4)
                        .padding(.top, 20)
                    Text(length.subtitle)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)

                    if let active = store.activeChallenge(length) {
                        activeView(active)
                    } else {
                        setupView
                    }

                    let past = store.data.challenges.filter { $0.length == length && !$0.isActive }
                    if !past.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Historial").font(.headline)
                            ForEach(past) { c in
                                HStack {
                                    Image(systemName: c.isFinished ? "trophy.fill" : "xmark.circle")
                                        .foregroundStyle(c.isFinished ? Theme.reminder : Theme.textTertiary)
                                    Text(c.title)
                                    Spacer()
                                    Text(c.startDate.formatted("dMMMyy")).foregroundStyle(Theme.textSecondary)
                                }
                                .font(.subheadline)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    }
                }
                .padding(20)
            }
            .background(Theme.background)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
        }
    }

    private var setupView: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("Nombre del reto", text: $title)
                .font(.title3.weight(.semibold))
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14).fill(Theme.fill))
            Text("Reglas diarias").font(.headline)
            ForEach(rules, id: \.self) { rule in
                HStack {
                    Image(systemName: "checkmark.circle").foregroundStyle(Theme.accent)
                    Text(rule)
                    Spacer()
                    Button { rules.removeAll { $0 == rule } } label: {
                        Image(systemName: "minus.circle").foregroundStyle(Theme.textTertiary)
                    }
                }
            }
            HStack {
                TextField("Añadir regla", text: $newRule).onSubmit(addRule)
                Button(action: addRule) { Image(systemName: "plus.circle.fill") }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.fill))

            PrimaryButton(title: "Empezar reto", systemImage: "flag.checkered", tint: Theme.accent) {
                addRule()
                store.start(Challenge(length: length,
                                      title: title.isEmpty ? "Reto de \(length.title.lowercased())" : title,
                                      rules: rules, startDate: Date()))
                store.show("¡Reto iniciado! A por ello.", icon: "flag.checkered")
            }
            .padding(.top, 8)
        }
        .card()
    }

    private func addRule() {
        let t = newRule.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, !rules.contains(t) else { return }
        rules.append(t)
        newRule = ""
    }

    private func activeView(_ c: Challenge) -> some View {
        VStack(spacing: 18) {
            Text(c.title).font(.title2.weight(.semibold))
            ZStack {
                ProgressRing(progress: c.progress, lineWidth: 12, color: Theme.accent)
                VStack {
                    Text("\(c.completedDays.count)").font(.system(size: 44, weight: .semibold, design: .rounded))
                    Text("de \(length.days) días").font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(width: 160, height: 160)

            VStack(alignment: .leading, spacing: 8) {
                ForEach(c.rules, id: \.self) { rule in
                    Label(rule, systemImage: "checkmark.circle").foregroundStyle(Theme.textPrimary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Calendario del reto
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(0..<length.days, id: \.self) { i in
                    let day = c.startDate.startOfDay.adding(days: i)
                    let done = c.completedDays.contains(DayKey.of(day))
                    let future = day > Date()
                    Button {
                        store.toggleChallengeDay(c, date: day)
                        dayTaps += 1
                    } label: {
                        Text("\(i + 1)")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .foregroundStyle(done ? Theme.onInverse : Theme.textPrimary)
                            .background(RoundedRectangle(cornerRadius: 9)
                                .fill(done ? Theme.accent : (future ? Theme.fill.opacity(0.5) : Theme.fill)))
                    }
                    .buttonStyle(.plain)
                    .disabled(future)
                }
            }

            let todayDone = c.completedDays.contains(DayKey.of(Date()))
            PrimaryButton(title: todayDone ? "Hoy completado ✓" : "He cumplido hoy",
                          systemImage: todayDone ? nil : "checkmark",
                          tint: todayDone ? Theme.fillStrong : Theme.accent,
                          foreground: todayDone ? Theme.textPrimary : Theme.onInverse) {
                store.toggleChallengeDay(c)
                dayTaps += 1
            }
            .sensoryFeedback(.success, trigger: dayTaps)
            Button("Abandonar reto", role: .destructive) { store.abandon(c) }
                .font(.subheadline)
        }
        .card()
    }
}

// MARK: - Controles compartidos

struct WeekdayPicker: View {
    @Binding var selection: Set<Int>

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Weekdays.ordered, id: \.self) { wd in
                let on = selection.contains(wd)
                Text(Weekdays.short(wd))
                    .font(.subheadline.weight(.semibold))
                    .frame(width: 34, height: 34)
                    .foregroundStyle(on ? Theme.onInverse : Theme.textPrimary)
                    .background(Circle().fill(on ? Theme.inverse : Theme.fill))
                    .onTapGesture {
                        if on { selection.remove(wd) } else { selection.insert(wd) }
                    }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

struct IconPickerRow: View {
    let icons: [String]
    @Binding var selection: String
    var color: Color

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(icons, id: \.self) { icon in
                    Image(systemName: icon)
                        .frame(width: 40, height: 40)
                        .foregroundStyle(selection == icon ? Theme.onInverse : color)
                        .background(Circle().fill(selection == icon ? color : Theme.fill))
                        .onTapGesture { selection = icon }
                }
            }
            .padding(.vertical, 4)
        }
    }
}
