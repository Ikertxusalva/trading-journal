import SwiftUI
import Charts

// MARK: - Biblioteca de ejercicios

struct ExerciseLibraryView: View {
    @EnvironmentObject var store: AppStore
    @State private var query = ""
    @State private var part: BodyPart?
    @State private var mineOnly = false
    @State private var selected: Exercise?
    @State private var creating = false
    @State private var editing: Exercise?
    @State private var toDelete: Exercise?

    private var filtered: [Exercise] { store.searchExercises(query, part: part, mineOnly: mineOnly) }

    var body: some View {
        List {
            Section {
                BodyPartFilter(selection: $part, mineOnly: $mineOnly,
                               showMine: store.exercises.contains(where: \.isCustom))
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            ForEach(filtered) { ex in
                Button { selected = ex } label: { ExerciseRow(exercise: ex) }
                    .foregroundStyle(Theme.textPrimary)
                    .swipeActions {
                        if ex.isCustom {
                            Button("Eliminar", role: .destructive) { toDelete = ex }
                            Button("Editar") { editing = ex }.tint(Theme.workout)
                        }
                    }
            }
            if filtered.isEmpty {
                CreateExercisePrompt(query: query, mineOnly: mineOnly) { creating = true }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .searchable(text: $query, prompt: "Buscar ejercicio o músculo")
        .navigationTitle("Ejercicios")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { creating = true } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Crear ejercicio")
                    .accessibilityIdentifier("exercises.create")
            }
        }
        .sheet(item: $selected) { ExerciseDetailView(exercise: $0) }
        .sheet(isPresented: $creating) { CustomExerciseEditor(initialName: query) }
        .sheet(item: $editing) { CustomExerciseEditor(existing: $0) }
        .confirmationDialog("¿Eliminar «\(toDelete?.name ?? "")»?", isPresented: .init(
            get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }), titleVisibility: .visible) {
            Button("Eliminar ejercicio", role: .destructive) {
                if let toDelete { store.deleteCustomExercise(toDelete.id) }
            }
        } message: {
            Text(toDelete.map { store.deleteExerciseWarning($0.id) } ?? "")
        }
    }
}

/// Fila que invita a crear un ejercicio cuando la búsqueda no encuentra nada.
private struct CreateExercisePrompt: View {
    let query: String
    let mineOnly: Bool
    let create: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Text(query.isEmpty
                 ? (mineOnly ? "Aún no has creado ejercicios." : "No hay ejercicios con este filtro.")
                 : "No hay ningún ejercicio con «\(query)».")
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            Button(action: create) {
                Label(query.isEmpty ? "Crear ejercicio" : "Crear «\(query)»", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.workout)
            .accessibilityIdentifier("exercises.createFromSearch")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}

struct BodyPartFilter: View {
    @Binding var selection: BodyPart?
    @Binding var mineOnly: Bool
    var showMine = false

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Button { selection = nil; mineOnly = false } label: {
                    Chip(title: "Todo", selected: selection == nil && !mineOnly)
                }
                if showMine || mineOnly {
                    Button { mineOnly.toggle() } label: {
                        Chip(title: "Míos", systemImage: "person.fill", selected: mineOnly, tint: Theme.workout)
                    }
                    .accessibilityIdentifier("exercises.filterMine")
                }
                ForEach(BodyPart.allCases) { p in
                    Button { selection = selection == p ? nil : p } label: { Chip(title: p.title, selected: selection == p) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .buttonStyle(.plain)
        }
    }
}

struct ExerciseRow: View {
    let exercise: Exercise

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: exercise.bodyPart.icon)
                .font(.system(size: 17))
                .foregroundStyle(Theme.workout)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 11).fill(Theme.workout.opacity(0.12)))
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(exercise.name).font(.subheadline.weight(.semibold))
                    if exercise.isCustom { PersonalBadge() }
                }
                Text("\(exercise.target) · \(exercise.equipment.title)")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            if exercise.mode == .time {
                Image(systemName: "timer").font(.caption).foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Etiqueta de los ejercicios creados por el usuario.
struct PersonalBadge: View {
    var body: some View {
        Text("Tuyo")
            .font(.caption2.weight(.bold))
            .foregroundStyle(Theme.workout)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(Theme.workout.opacity(0.14)))
            .accessibilityLabel("Ejercicio personal")
    }
}

struct ExerciseDetailView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let exercise: Exercise
    @State private var editing = false

    var body: some View {
        // Tras editarlo se muestran los datos nuevos.
        let exercise = store.data.customExercises.first { $0.id == self.exercise.id } ?? self.exercise
        let history: [(Date, SetLog)] = store.data.sessions
            .sorted { $0.start < $1.start }
            .flatMap { s in s.exercises.filter { $0.exerciseID == exercise.id }.flatMap { $0.sets.map { (s.start, $0) } } }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 8) {
                        Chip(title: exercise.bodyPart.title, systemImage: exercise.bodyPart.icon)
                        Chip(title: exercise.equipment.title)
                        if exercise.isCustom { PersonalBadge() }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Músculo principal").font(.caption).foregroundStyle(Theme.textSecondary)
                        Text(exercise.target).font(.headline)
                        if !exercise.secondary.isEmpty {
                            Text("Secundarios: " + exercise.secondary.joined(separator: ", "))
                                .font(.subheadline).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()

                    if !exercise.instructions.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Cómo se hace").font(.headline)
                            ForEach(Array(exercise.instructions.enumerated()), id: \.offset) { i, step in
                                HStack(alignment: .top, spacing: 10) {
                                    Text("\(i + 1)")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(Theme.onInverse)
                                        .frame(width: 22, height: 22)
                                        .background(Circle().fill(Theme.workout))
                                    Text(step).font(.subheadline)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    }

                    if exercise.mode != .time {
                        ExerciseProgressCard(exerciseID: exercise.id)
                    }

                    if !history.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Tu historial").font(.headline)
                            let best = history.map { $0.1 }.max { $0.weight < $1.weight }
                            if let best, best.weight > 0 {
                                Text("Mejor peso: \(best.weight.clean) kg × \(best.reps)")
                                    .foregroundStyle(Theme.reminder)
                            }
                            ForEach(Array(history.suffix(10).reversed().enumerated()), id: \.offset) { _, entry in
                                HStack {
                                    Text(entry.0.formatted("dMMM")).foregroundStyle(Theme.textSecondary)
                                    Spacer()
                                    Text(exercise.mode == .time ? "\(entry.1.seconds) s" : "\(entry.1.weight.clean) kg × \(entry.1.reps)")
                                }
                                .font(.subheadline)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    }
                }
                .foregroundStyle(Theme.textPrimary)
                .padding(20)
            }
            .background(Theme.background)
            .navigationTitle(exercise.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
                if exercise.isCustom && !exercise.isArchived {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Editar") { editing = true }
                            .accessibilityIdentifier("exerciseDetail.edit")
                    }
                }
            }
            .sheet(isPresented: $editing) {
                CustomExerciseEditor(existing: exercise, onDelete: { dismiss() })
            }
        }
    }
}

// MARK: - Crear o editar un ejercicio personal

struct CustomExerciseEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let existing: Exercise?
    var onSave: (Exercise) -> Void
    var onDelete: () -> Void

    @State private var name: String
    @State private var part: BodyPart
    @State private var equipment: Equipment
    @State private var target: String
    @State private var secondary: String
    @State private var steps: String
    @State private var timed: Bool
    @State private var confirmDelete = false

    init(existing: Exercise? = nil, initialName: String = "",
         onSave: @escaping (Exercise) -> Void = { _ in }, onDelete: @escaping () -> Void = {}) {
        self.existing = existing
        self.onSave = onSave
        self.onDelete = onDelete
        _name = State(initialValue: existing?.name ?? initialName.trimmingCharacters(in: .whitespaces))
        _part = State(initialValue: existing?.bodyPart ?? .chest)
        _equipment = State(initialValue: existing?.equipment ?? .dumbbell)
        _target = State(initialValue: existing?.target ?? "")
        _secondary = State(initialValue: existing?.secondary.joined(separator: ", ") ?? "")
        _steps = State(initialValue: existing?.instructions.joined(separator: "\n") ?? "")
        _timed = State(initialValue: existing?.mode == .time)
    }

    private var problem: AppStore.CustomExerciseProblem? {
        store.customExerciseProblem(name: name, excluding: existing?.id)
    }

    /// Con entrenos registrados no se puede cambiar cómo se mide.
    private var modeLocked: Bool {
        existing.map { store.exerciseUsage($0.id).sessions > 0 } ?? false
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre (p. ej. Hip thrust en máquina)", text: $name)
                        .font(.headline)
                        .accessibilityIdentifier("customExercise.name")
                    Picker("Parte del cuerpo", selection: $part) {
                        ForEach(BodyPart.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Material", selection: $equipment) {
                        ForEach(Equipment.allCases) { Text($0.title).tag($0) }
                    }
                } footer: {
                    if case .duplicateName = problem, let problem {
                        Text(problem.message).foregroundStyle(Theme.danger)
                            .accessibilityIdentifier("customExercise.problem")
                    }
                }

                Section("Músculos") {
                    TextField("Principal (si lo dejas vacío: \(part.title))", text: $target)
                    TextField("Secundarios, separados por comas", text: $secondary)
                }

                Section {
                    Toggle("Se mide por tiempo", isOn: $timed)
                        .disabled(modeLocked)
                        .accessibilityIdentifier("customExercise.timed")
                } header: {
                    Text("Registro")
                } footer: {
                    Text(modeLocked
                         ? "Ya tiene entrenos registrados, así que no se puede cambiar cómo se mide."
                         : timed ? "Registrarás series de segundos, como una plancha."
                                 : "Registrarás series de repeticiones y peso.")
                }

                Section {
                    TextField("Un paso por línea", text: $steps, axis: .vertical)
                        .lineLimit(3...8)
                } header: {
                    Text("Cómo se hace (opcional)")
                }

                if let existing {
                    Section {
                        Button("Eliminar ejercicio", role: .destructive) { confirmDelete = true }
                            .accessibilityIdentifier("customExercise.delete")
                    } footer: {
                        Text(store.deleteExerciseWarning(existing.id))
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(existing == nil ? "Nuevo ejercicio" : "Editar ejercicio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: save)
                        .disabled(problem != nil)
                        .accessibilityIdentifier("customExercise.save")
                }
            }
            .confirmationDialog("¿Eliminar «\(existing?.name ?? "")»?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Eliminar ejercicio", role: .destructive) {
                    guard let existing else { return }
                    store.deleteCustomExercise(existing.id)
                    dismiss()
                    onDelete()
                }
            } message: {
                Text(existing.map { store.deleteExerciseWarning($0.id) } ?? "")
            }
        }
    }

    private func save() {
        let draft = Exercise(
            id: existing?.id ?? "", name: name, bodyPart: part, equipment: equipment, target: target,
            secondary: secondary.split(separator: ",").map(String.init),
            instructions: steps.components(separatedBy: .newlines),
            mode: timed ? .time : .reps, isCustom: true)
        guard let saved = store.saveCustomExercise(draft) else { return }
        haptic(.success)
        onSave(saved)
        dismiss()
    }
}

// MARK: - Selector de ejercicios

struct ExercisePicker: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var onPick: (Exercise) -> Void
    @State private var query = ""
    @State private var part: BodyPart?
    @State private var mineOnly = false
    @State private var creating = false
    @State private var editing: Exercise?
    /// Ejercicio recién creado: se añade al cerrarse el editor.
    @State private var created: Exercise?

    private var results: [Exercise] { store.searchExercises(query, part: part, mineOnly: mineOnly) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    BodyPartFilter(selection: $part, mineOnly: $mineOnly,
                                   showMine: store.exercises.contains(where: \.isCustom))
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                if !results.isEmpty {
                    Button { creating = true } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Crear ejercicio personalizado").font(.subheadline.weight(.semibold))
                                Text("Si no está en la lista, añádelo tú")
                                    .font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                        } icon: {
                            Image(systemName: "plus")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(Theme.workout)
                                .frame(width: 40, height: 40)
                                .background(RoundedRectangle(cornerRadius: 11)
                                    .strokeBorder(Theme.workout.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
                        }
                    }
                    .foregroundStyle(Theme.textPrimary)
                    .accessibilityIdentifier("exercisePicker.create")
                }
                ForEach(results) { ex in
                    Button {
                        onPick(ex)
                        dismiss()
                    } label: { ExerciseRow(exercise: ex) }
                    .foregroundStyle(Theme.textPrimary)
                    .contextMenu {
                        if ex.isCustom {
                            Button { editing = ex } label: { Label("Editar", systemImage: "pencil") }
                        }
                    }
                }
                if results.isEmpty {
                    CreateExercisePrompt(query: query, mineOnly: mineOnly) { creating = true }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Buscar")
            .navigationTitle("Añadir ejercicio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
            .sheet(isPresented: $creating, onDismiss: {
                // Lo que se crea desde aquí se añade directamente al entreno o la rutina.
                guard let created else { return }
                self.created = nil
                onPick(created)
                dismiss()
            }) {
                CustomExerciseEditor(initialName: query) { created = $0 }
            }
            .sheet(item: $editing) { CustomExerciseEditor(existing: $0) }
        }
    }
}

// MARK: - Editor de rutinas de entreno

struct TemplateEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let isNew: Bool
    @State private var draft: WorkoutTemplate
    @State private var showPicker = false

    static let emojis = ["💪", "🏋️", "🦵", "🫸", "🫷", "🔥", "⚡️", "🏃", "🧘", "🏠", "🚴", "🥊"]

    init(template: WorkoutTemplate?) {
        isNew = template == nil
        _draft = State(initialValue: template ?? WorkoutTemplate(name: ""))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Nombre (p. ej. Empuje)", text: $draft.name)
                        .font(.title3.weight(.semibold))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(Self.emojis, id: \.self) { e in
                                Text(e)
                                    .font(.title2)
                                    .frame(width: 42, height: 42)
                                    .background(Circle().fill(draft.emoji == e ? Theme.fillStrong : Color.clear))
                                    .onTapGesture { draft.emoji = e }
                            }
                        }
                    }
                }
                Section("Días de la semana") {
                    WeekdayPicker(selection: $draft.weekdays)
                }
                Section("Ejercicios") {
                    ForEach($draft.exercises) { $planned in
                        let ex = store.exercise(planned.exerciseID)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(ex?.name ?? planned.exerciseID).font(.headline)
                            HStack {
                                Stepper("\(planned.sets) series", value: $planned.sets, in: 1...10)
                            }
                            if ex?.mode == .time {
                                Stepper("\(planned.seconds) s", value: $planned.seconds, in: 5...600, step: 5)
                            } else {
                                Stepper("\(planned.reps) reps", value: $planned.reps, in: 1...50)
                            }
                            Stepper("Descanso \(planned.restSeconds) s", value: $planned.restSeconds, in: 0...600, step: 15)
                        }
                        .font(.subheadline)
                        .padding(.vertical, 4)
                    }
                    .onDelete { draft.exercises.remove(atOffsets: $0) }
                    .onMove { draft.exercises.move(fromOffsets: $0, toOffset: $1) }

                    Button { showPicker = true } label: { Label("Añadir ejercicio", systemImage: "plus") }
                }
                Section("Notas") {
                    TextField("Notas", text: $draft.notes, axis: .vertical)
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
            .navigationTitle(isNew ? "Nueva rutina de entreno" : "Editar rutina")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        store.upsert(draft)
                        dismiss()
                    }
                    .disabled(draft.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .sheet(isPresented: $showPicker) {
                ExercisePicker { ex in
                    draft.exercises.append(PlannedExercise(exerciseID: ex.id, sets: 3,
                                                           reps: 10, seconds: 40,
                                                           restSeconds: ex.mode == .time ? 45 : 90))
                }
            }
        }
    }
}

// MARK: - Progresión de un ejercicio

/// 1RM estimado a lo largo del tiempo y peso propuesto para la próxima vez.
struct ExerciseProgressCard: View {
    @EnvironmentObject var store: AppStore
    let exerciseID: String

    var body: some View {
        let points = store.oneRMHistory(for: exerciseID)
        let advice = store.nextWeightAdvice(for: exerciseID)
        if !points.isEmpty || advice != nil {
            VStack(alignment: .leading, spacing: 12) {
                if let last = points.last {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("1RM estimado").font(.caption).foregroundStyle(Theme.textSecondary)
                            Text("\(Int(last.oneRM.rounded())) kg").font(.title2.weight(.bold))
                        }
                        Spacer()
                        if let best = points.map(\.oneRM).max() {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("Mejor").font(.caption).foregroundStyle(Theme.textSecondary)
                                Label("\(Int(best.rounded())) kg", systemImage: "trophy.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Theme.reminder)
                            }
                        }
                    }
                    if points.count >= 2, let first = points.first {
                        let delta = Int((last.oneRM - first.oneRM).rounded())
                        Text(delta == 0 ? "Igual que en tu primera sesión"
                             : "\(delta > 0 ? "+" : "")\(delta) kg desde el \(first.date.formatted("dMMM"))")
                            .font(.caption)
                            .foregroundStyle(delta > 0 ? Theme.workout : Theme.textSecondary)
                        let bestValue = points.map(\.oneRM).max() ?? 0
                        Chart(points) { p in
                            LineMark(x: .value("Fecha", p.date), y: .value("1RM", p.oneRM))
                                .interpolationMethod(.catmullRom)
                                .foregroundStyle(Theme.workout)
                            PointMark(x: .value("Fecha", p.date), y: .value("1RM", p.oneRM))
                                .foregroundStyle(p.oneRM >= bestValue - 0.01 ? Theme.reminder : Theme.workout)
                                .symbolSize(p.oneRM >= bestValue - 0.01 ? 60 : 22)
                        }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .frame(height: 150)
                        .accessibilityLabel("Evolución del 1RM estimado")
                    }
                }
                if let advice {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "arrow.up.forward.circle.fill")
                            .font(.title3)
                            .foregroundStyle(Theme.workout)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Próxima vez: \(advice.weight.clean) kg").font(.subheadline.weight(.semibold))
                            Text(advice.reason).font(.caption).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("exercise.nextWeight")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }
}
