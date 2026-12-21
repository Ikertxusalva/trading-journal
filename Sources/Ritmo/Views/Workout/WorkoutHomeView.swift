import SwiftUI
import Charts

/// Sección de entrenamiento. Adapta las ideas de openGym — rutinas semanales,
/// entreno guiado, registro de series, temporizador de descanso, marcas personales,
/// mapa de actividad y peso corporal — a la interfaz de Ritmo.
struct WorkoutHomeView: View {
    @EnvironmentObject var store: AppStore
    @State private var editingTemplate: WorkoutTemplate?
    @State private var creatingTemplate = false
    @State private var showPlans = false
    @State private var showLibrary = false
    @State private var showActive = false
    @State private var showWeight = false
    @State private var openSession: WorkoutSession?
    @State private var openExercise: Exercise?
    @State private var showReport = false
    /// Entreno a punto de empezar mientras se pregunta por la versión suave.
    @State private var pendingStart: PendingStart?

    private var todays: [WorkoutTemplate] {
        store.data.templates.filter { $0.weekdays.contains(Date().weekday) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    WorkoutHero(onLibrary: { showLibrary = true },
                                onWeight: { showWeight = true },
                                onReport: { showReport = true },
                                onFreeWorkout: { begin(.template(nil)) },
                                onNewRoutine: { creatingTemplate = true },
                                onPlans: { showPlans = true })
                    if !store.lastWorkoutRecords.isEmpty {
                        NewRecordsCard(records: store.lastWorkoutRecords,
                                       onOpen: { id in openExercise = store.exercise(id) },
                                       onClose: { withAnimation { store.lastWorkoutRecords = [] } })
                    }
                    NextWorkoutCard(onStart: { t in begin(.template(t)) },
                                    onRepeat: { begin(.repeatLast) })
                    WeekSummaryCard { showReport = true }
                        .padding(.bottom, 8)
                    templatesSection
                    ActivityHeatmap()
                    progressSection
                    historySection
                        .sheet(item: $openExercise) { ExerciseDetailView(exercise: $0) }
                }
                .padding(.horizontal, Theme.padding)
                .padding(.top, 8)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .sheet(item: $editingTemplate) { TemplateEditor(template: $0) }
            .sheet(isPresented: $creatingTemplate) { TemplateEditor(template: nil) }
            .sheet(isPresented: $showPlans) { StarterPlansSheet() }
            .sheet(isPresented: $showWeight) { BodyWeightSheet() }
            .sheet(item: $openSession) { SessionDetailView(session: $0) }
            .navigationDestination(isPresented: $showLibrary) { ExerciseLibraryView() }
            .fullScreenCover(isPresented: $showActive) { ActiveWorkoutView() }
            .sheet(isPresented: $showReport) { WeekReportView() }
            .confirmationDialog(lowReadinessTitle, isPresented: Binding(
                get: { pendingStart != nil }, set: { if !$0 { pendingStart = nil } }),
                titleVisibility: .visible, presenting: pendingStart) { start in
                Button("Versión suave") { run(start, lighter: true) }
                Button("Entrenar normal") { run(start, lighter: false) }
                Button("Cancelar", role: .cancel) {}
            } message: { _ in
                Text(lowReadinessReason + " La versión suave baja un 10 % el peso y quita una serie en los ejercicios que tienen más de dos.")
            }
        }
    }

    // MARK: Empezar (con aviso de preparación baja)

    enum PendingStart {
        case template(WorkoutTemplate?)
        case repeatLast
    }

    private var lowReadinessTitle: String {
        store.lowReadinessToday().map { "Preparación baja hoy: \($0)" } ?? "Preparación baja hoy"
    }

    private var lowReadinessReason: String {
        if let w = store.data.health?.nightSignalWarning(on: Date()) {
            return "\(w) sobre tu media esta noche: puede ser cansancio o el inicio de un resfriado."
        }
        return "Has dormido o recuperado peor de lo habitual."
    }

    /// Si ya hay un entreno en curso lo abre; si la preparación de hoy es baja
    /// pregunta antes si prefieres la versión suave.
    private func begin(_ start: PendingStart) {
        if store.activeSession != nil { showActive = true; return }
        if store.lowReadinessToday() != nil { pendingStart = start; return }
        run(start, lighter: false)
    }

    private func run(_ start: PendingStart, lighter: Bool) {
        pendingStart = nil
        switch start {
        case .template(let t): store.startWorkout(from: t, lighter: lighter)
        case .repeatLast: store.repeatLastWorkout(lighter: lighter)
        }
        showActive = store.activeSession != nil
    }

    private var header: some View {
        HStack(alignment: .bottom) {
            ScreenHeader(title: "Entreno", subtitle: "Planifica, entrena y mide tu progreso.")
            Spacer()
            Button { showLibrary = true } label: {
                Image(systemName: "books.vertical")
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Theme.fill))
            }
            .foregroundStyle(Theme.textPrimary)
            .accessibilityLabel("Biblioteca de ejercicios")
        }
    }

    private var statsRow: some View {
        let lastWeight = store.data.bodyWeights.last
        return HStack(spacing: 10) {
            StatTile(value: "\(store.workoutsThisWeek())", label: "semana", icon: "calendar", tint: Theme.workout) {}
            StatTile(value: "\(store.workoutStreakWeeks())", label: "racha", icon: "flame.fill", tint: Theme.reminder) {}
            StatTile(value: lastWeight.map { String(format: "%.1f", $0.kg) } ?? "—", label: "peso kg", icon: "scalemass", tint: Theme.calendar) {
                showWeight = true
            }
        }
    }

    private var todayCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(todays.isEmpty ? "Hoy: descanso o entreno libre" : "Toca hoy")
                    .font(.headline)
                Spacer()
                Text(Date().formatted("EEEEd").sentenceCased)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            ForEach(todays) { t in
                let done = store.data.sessions.contains { $0.templateID == t.id && $0.start.isSameDay(Date()) }
                HStack {
                    Text(t.emoji).font(.title)
                    VStack(alignment: .leading) {
                        Text(t.name).font(.title3.weight(.semibold))
                        Text("\(t.exercises.count) ejercicios · \(t.exercises.reduce(0) { $0 + $1.sets }) series")
                            .font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    if done {
                        Image(systemName: "checkmark.circle.fill").font(.title).foregroundStyle(Theme.workout)
                    }
                }
            }
            PrimaryButton(
                title: store.activeSession != nil ? "Continuar entreno" : (todays.first.map { "Empezar \($0.name)" } ?? "Entreno libre"),
                systemImage: "play.fill",
                tint: Theme.workout
            ) {
                begin(.template(todays.first))
            }
            if store.activeSession == nil, let last = store.data.sessions.max(by: { $0.start < $1.start }) {
                SecondaryButton(title: "Repetir último: \(last.name)", systemImage: "arrow.counterclockwise") {
                    begin(.repeatLast)
                }
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .card()
    }

    private var templatesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Mis rutinas", trailing: "Nueva") { creatingTemplate = true }
            if store.data.templates.isEmpty {
                Button { showPlans = true } label: {
                    DashedEmptyState(text: "Aún no tienes rutinas.\nElige un plan de inicio o crea la tuya.", height: 130)
                }
                .buttonStyle(.plain)
            } else {
                ForEach(store.data.templates) { t in
                    TemplateCard(template: t,
                                 onStart: { begin(.template(t)) },
                                 onEdit: { editingTemplate = t })
                }
            }
            Button { showPlans = true } label: {
                Label("Planes de inicio", systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 4])).foregroundStyle(Theme.strokeStrong))
            }
            .foregroundStyle(Theme.textPrimary)
        }
    }

    @ViewBuilder
    private var progressSection: some View {
        let prs = store.personalRecords()
        let weights = store.data.bodyWeights.suffix(60)
        if !prs.isEmpty || !weights.isEmpty || !store.data.sessions.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Progreso")
                let volume = store.weeklyVolume()
                if volume.contains(where: { $0.volume > 0 }) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Volumen semanal").font(.headline)
                            Spacer()
                            Text("\(Int(volume.last?.volume ?? 0)) kg esta semana")
                                .font(.caption).foregroundStyle(Theme.textSecondary)
                        }
                        Chart(volume) { w in
                            BarMark(x: .value("Semana", w.week, unit: .weekOfYear), y: .value("kg", w.volume))
                                .foregroundStyle(w.week == volume.last?.week ? Theme.workout : Theme.workout.opacity(0.35))
                                .cornerRadius(6)
                        }
                        .chartXAxis {
                            AxisMarks(values: .stride(by: .weekOfYear, count: 2)) { _ in
                                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                            }
                        }
                        .frame(height: 140)
                    }
                    .card()
                }
                if weights.count >= 2 {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Peso corporal").font(.headline)
                            Spacer()
                            Button("Registrar") { showWeight = true }.font(.caption.weight(.semibold))
                        }
                        Chart(Array(weights)) { entry in
                            LineMark(x: .value("Fecha", entry.date), y: .value("kg", entry.kg))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(Theme.workout)
                            PointMark(x: .value("Fecha", entry.date), y: .value("kg", entry.kg))
                                .foregroundStyle(Theme.workout)
                                .symbolSize(18)
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .frame(height: 140)
                    }
                    .card()
                }
                if !prs.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Marcas personales", systemImage: "trophy.fill")
                            .font(.headline)
                            .foregroundStyle(Theme.reminder)
                        let recent = store.recentRecordExerciseIDs()
                        ForEach(prs.prefix(6)) { pr in
                            Button { openExercise = pr.exercise } label: {
                                HStack {
                                    Text(pr.exercise.name).font(.subheadline)
                                    if recent.contains(pr.exercise.id) {
                                        Text("NUEVO")
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(Theme.onInverse)
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(Capsule().fill(Theme.reminder))
                                    }
                                    Spacer()
                                    VStack(alignment: .trailing, spacing: 0) {
                                        Text("\(pr.weight.clean) kg × \(pr.reps)").font(.subheadline.weight(.semibold))
                                        Text("1RM est. \(Int(pr.oneRM.rounded())) kg").font(.caption2).foregroundStyle(Theme.textSecondary)
                                    }
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textTertiary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("pr.\(pr.exercise.id)")
                        }
                    }
                    .card()
                }
            }
        }
    }

    @ViewBuilder
    private var historySection: some View {
        let sessions = store.data.sessions.sorted { $0.start > $1.start }
        if !sessions.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Historial")
                VStack(spacing: 0) {
                    ForEach(sessions.prefix(15)) { s in
                        Button { openSession = s } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.name).font(.subheadline.weight(.semibold))
                                    Text(s.start.formatted("EEEdMMM").sentenceCased)
                                        .font(.caption).foregroundStyle(Theme.textSecondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(s.duration.clock).font(.caption.monospacedDigit())
                                    Text("\(Int(s.volume)) kg · \(s.completedSets) series")
                                        .font(.caption2).foregroundStyle(Theme.textSecondary)
                                }
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textTertiary)
                            }
                            .foregroundStyle(Theme.textPrimary)
                            .padding(12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .card(padding: 4)
            }
        }
    }
}

extension Double {
    /// 80 → "80", 82.5 → "82.5"
    var clean: String {
        truncatingRemainder(dividingBy: 1) == 0 ? String(Int(self)) : String(format: "%.1f", self)
    }
}

struct TemplateCard: View {
    @EnvironmentObject var store: AppStore
    let template: WorkoutTemplate
    var onStart: () -> Void
    var onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Text(template.emoji)
                    .font(.system(size: 26))
                    .frame(width: 48, height: 48)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.workout.opacity(0.15)))
                VStack(alignment: .leading, spacing: 3) {
                    Text(template.name).font(.title3.weight(.semibold))
                    Text(template.weekdays.isEmpty ? "Sin día fijo" :
                            Weekdays.ordered.filter { template.weekdays.contains($0) }.map(Weekdays.name).joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Button(action: onEdit) {
                    Image(systemName: "ellipsis")
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Theme.fill))
                }
                .buttonStyle(.plain)
            }
            Text(template.exercises.compactMap { store.exercise($0.exerciseID)?.name }.joined(separator: ", "))
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(2)
            Button(action: onStart) {
                Label("Empezar", systemImage: "play.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.onInverse)
                    .padding(.horizontal, 16).padding(.vertical, 9)
                    .background(Capsule().fill(Theme.workout))
            }
            .pressable()
        }
        .foregroundStyle(Theme.textPrimary)
        .card()
    }
}

/// Mapa de actividad de entreno de las últimas 18 semanas.
struct ActivityHeatmap: View {
    @EnvironmentObject var store: AppStore
    private let weeks = 18

    var body: some View {
        let start = Date().startOfWeek.adding(days: -7 * (weeks - 1))
        let byDay = Dictionary(grouping: store.data.sessions) { DayKey.of($0.start) }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Actividad").font(.headline)
                Spacer()
                Text("\(store.data.sessions.count) entrenos").font(.caption).foregroundStyle(Theme.textSecondary)
            }
            HStack(alignment: .top, spacing: 3) {
                ForEach(0..<weeks, id: \.self) { w in
                    VStack(spacing: 3) {
                        ForEach(0..<7, id: \.self) { d in
                            let day = start.adding(days: w * 7 + d)
                            let count = byDay[DayKey.of(day)]?.count ?? 0
                            RoundedRectangle(cornerRadius: 3)
                                .fill(day > Date() ? Theme.fill.opacity(0.5) :
                                        (count == 0 ? Theme.fill : Theme.workout.opacity(min(1, 0.45 + 0.3 * Double(count)))))
                                .frame(width: 14, height: 14)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .card()
    }
}

// MARK: - Planes de inicio

struct StarterPlansSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    ForEach(StarterPlans.all) { plan in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(plan.name).font(.title3.weight(.semibold))
                                Spacer()
                                Text("\(plan.minutes) min").font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                            HStack(spacing: 6) {
                                Chip(title: plan.level)
                                Chip(title: "\(Set(plan.templates.flatMap(\.weekdays)).count) días/semana")
                            }
                            Text(plan.summary).font(.subheadline).foregroundStyle(Theme.textSecondary)
                            ForEach(plan.templates) { t in
                                Text("\(t.emoji) \(t.name): " + t.exercises.compactMap { ExerciseLibrary.byID[$0.exerciseID]?.name }.joined(separator: ", "))
                                    .font(.caption)
                                    .foregroundStyle(Theme.textTertiary)
                            }
                            PrimaryButton(title: "Añadir plan", systemImage: "plus", tint: Theme.workout) {
                                store.install(plan)
                                dismiss()
                            }
                        }
                        .foregroundStyle(Theme.textPrimary)
                        .card()
                    }
                }
                .padding(20)
            }
            .background(Theme.background)
            .navigationTitle("Planes de inicio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
        }
    }
}

// MARK: - Peso corporal

struct BodyWeightSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var kg: Double = 70
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Peso")
                        Spacer()
                        TextField("kg", value: $kg, format: .number.precision(.fractionLength(0...1)))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                        Text("kg").foregroundStyle(Theme.textSecondary)
                    }
                    Stepper("Ajustar ±0,1", onIncrement: { kg += 0.1 }, onDecrement: { kg -= 0.1 })
                    DatePicker("Fecha", selection: $date, in: ...Date(), displayedComponents: .date)
                }
                Section("Registros") {
                    ForEach(store.data.bodyWeights.reversed()) { e in
                        LabeledContent(e.date.formatted("dMMMyyyy"), value: "\(e.kg.clean) kg")
                    }
                    .onDelete { idx in
                        let reversed = Array(store.data.bodyWeights.reversed())
                        let ids = idx.map { reversed[$0].id }
                        store.data.bodyWeights.removeAll { ids.contains($0.id) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Peso corporal")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { kg = store.data.bodyWeights.last?.kg ?? 70 }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        store.addWeight((kg * 10).rounded() / 10, date: date)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Detalle de sesión

struct SessionDetailView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let session: WorkoutSession

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Fecha", value: session.start.formatted("EEEEdMMMMyyyyHHmm").sentenceCased)
                    LabeledContent("Duración", value: session.duration.clock)
                    LabeledContent("Volumen", value: "\(Int(session.volume)) kg")
                    LabeledContent("Series", value: "\(session.completedSets)")
                }
                ForEach(session.exercises) { log in
                    Section(store.exercise(log.exerciseID)?.name ?? log.exerciseID) {
                        ForEach(Array(log.sets.enumerated()), id: \.offset) { i, set in
                            HStack {
                                Text("\(i + 1)").foregroundStyle(Theme.textSecondary).frame(width: 24)
                                if store.exercise(log.exerciseID)?.mode == .time {
                                    Text("\(set.seconds) s")
                                } else {
                                    Text("\(set.weight.clean) kg × \(set.reps)")
                                }
                            }
                        }
                    }
                }
                Section {
                    Button("Eliminar entreno", role: .destructive) {
                        store.delete(session)
                        dismiss()
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(session.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
        }
    }
}

// MARK: - Récords del último entreno

struct NewRecordsCard: View {
    let records: [RecordHit]
    var onOpen: (String) -> Void
    var onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(records.count == 1 ? "¡Nuevo récord!" : "¡\(records.count) récords nuevos!", systemImage: "trophy.fill")
                    .font(.headline)
                    .foregroundStyle(Theme.reminder)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(Theme.textTertiary)
                }
                .accessibilityLabel("Cerrar récords")
            }
            ForEach(records) { r in
                Button { onOpen(r.exerciseID) } label: {
                    HStack(alignment: .firstTextBaseline) {
                        Text(r.name).font(.subheadline.weight(.semibold))
                        Spacer()
                        VStack(alignment: .trailing, spacing: 0) {
                            Text("\(r.weight.clean) kg × \(r.reps)").font(.subheadline.weight(.semibold))
                            Text(r.kind == .weight ? "+\((r.weight - r.previous).clean) kg sobre tu mejor peso"
                                                   : "1RM est. \(Int(r.oneRM.rounded())) kg (+\(Int((r.oneRM - r.previous).rounded())))")
                                .font(.caption2).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .card()
        .accessibilityIdentifier("workout.newRecords")
    }
}
