import SwiftUI

// MARK: - Biblioteca de ejercicios

struct ExerciseLibraryView: View {
    @EnvironmentObject var store: AppStore
    @State private var query = ""
    @State private var part: BodyPart?
    @State private var selected: Exercise?
    @State private var creating = false

    private var filtered: [Exercise] {
        store.exercises.filter { ex in
            (part == nil || ex.bodyPart == part) &&
            (query.isEmpty || ex.name.localizedCaseInsensitiveContains(query) || ex.target.localizedCaseInsensitiveContains(query))
        }
        .sorted { $0.name < $1.name }
    }

    var body: some View {
        List {
            Section {
                BodyPartFilter(selection: $part)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            ForEach(filtered) { ex in
                Button { selected = ex } label: { ExerciseRow(exercise: ex) }
                    .foregroundStyle(Theme.textPrimary)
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
            }
        }
        .sheet(item: $selected) { ExerciseDetailView(exercise: $0) }
        .sheet(isPresented: $creating) { CustomExerciseEditor() }
    }
}

struct BodyPartFilter: View {
    @Binding var selection: BodyPart?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Button { selection = nil } label: { Chip(title: "Todo", selected: selection == nil) }
                ForEach(BodyPart.allCases) { p in
                    Button { selection = p } label: { Chip(title: p.title, selected: selection == p) }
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
                Text(exercise.name).font(.subheadline.weight(.semibold))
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

struct ExerciseDetailView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let exercise: Exercise

    var body: some View {
        let history: [(Date, SetLog)] = store.data.sessions
            .sorted { $0.start < $1.start }
            .flatMap { s in s.exercises.filter { $0.exerciseID == exercise.id }.flatMap { $0.sets.map { (s.start, $0) } } }
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 8) {
                        Chip(title: exercise.bodyPart.title, systemImage: exercise.bodyPart.icon)
                        Chip(title: exercise.equipment.title)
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
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
        }
    }
}

struct CustomExerciseEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var part: BodyPart = .chest
    @State private var equipment: Equipment = .dumbbell
    @State private var target = ""
    @State private var timed = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("Nombre", text: $name)
                Picker("Parte del cuerpo", selection: $part) {
                    ForEach(BodyPart.allCases) { Text($0.title).tag($0) }
                }
                Picker("Material", selection: $equipment) {
                    ForEach(Equipment.allCases) { Text($0.title).tag($0) }
                }
                TextField("Músculo principal", text: $target)
                Toggle("Se mide por tiempo", isOn: $timed)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Nuevo ejercicio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        store.data.customExercises.append(
                            Exercise(id: "custom-\(UUID().uuidString.prefix(8))", name: name, bodyPart: part,
                                     equipment: equipment, target: target.isEmpty ? part.title : target,
                                     mode: timed ? .time : .reps, isCustom: true))
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: - Selector de ejercicios

struct ExercisePicker: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    var onPick: (Exercise) -> Void
    @State private var query = ""
    @State private var part: BodyPart?

    private var results: [Exercise] {
        store.exercises
            .filter { ex in
                (part == nil || ex.bodyPart == part) &&
                (query.isEmpty || ex.name.localizedCaseInsensitiveContains(query))
            }
            .sorted { $0.name < $1.name }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    BodyPartFilter(selection: $part)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                ForEach(results) { ex in
                    Button {
                        onPick(ex)
                        dismiss()
                    } label: { ExerciseRow(exercise: ex) }
                    .foregroundStyle(Theme.textPrimary)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Buscar")
            .navigationTitle("Añadir ejercicio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } } }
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
