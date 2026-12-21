import Foundation

/// Ejercicios personales: los que cada usuario crea, sin límite de cantidad.
extension AppStore {
    enum CustomExerciseProblem: Equatable {
        case emptyName
        case duplicateName(String)

        var message: String {
            switch self {
            case .emptyName: "Ponle un nombre al ejercicio."
            case .duplicateName(let other): "Ya existe «\(other)». Usa otro nombre."
            }
        }
    }

    /// Clave para comparar nombres: sin mayúsculas, tildes ni espacios de más.
    static func exerciseNameKey(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_ES"))
    }

    /// Por qué no se puede guardar un ejercicio con ese nombre, o nil si se puede.
    /// `excluding`: el propio ejercicio cuando se está editando.
    func customExerciseProblem(name: String, excluding id: String? = nil) -> CustomExerciseProblem? {
        let key = Self.exerciseNameKey(name)
        guard !key.isEmpty else { return .emptyName }
        if let other = exercises.first(where: { $0.id != id && Self.exerciseNameKey($0.name) == key }) {
            return .duplicateName(other.name)
        }
        return nil
    }

    /// Busca ejercicios por nombre o músculo sin tener en cuenta mayúsculas ni tildes
    /// («press banca» encuentra «Press de banca» y «biceps» encuentra «Bíceps»).
    func searchExercises(_ query: String, part: BodyPart? = nil, mineOnly: Bool = false) -> [Exercise] {
        let words = Self.exerciseNameKey(query).split(separator: " ")
        return exercises
            .filter { ex in
                guard part == nil || ex.bodyPart == part, !mineOnly || ex.isCustom else { return false }
                let haystack = Self.exerciseNameKey(([ex.name, ex.target] + ex.secondary).joined(separator: " "))
                return words.allSatisfy { haystack.contains($0) }
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Qué pasará al eliminar un ejercicio personal, para el aviso de confirmación.
    func deleteExerciseWarning(_ id: String) -> String {
        let use = exerciseUsage(id)
        var parts: [String] = []
        if use.templates > 0 {
            parts.append(use.templates == 1 ? "Se quitará de 1 rutina." : "Se quitará de \(use.templates) rutinas.")
        }
        parts.append(use.sessions > 0 ? "Tus entrenos pasados lo conservan en el historial."
                                      : "Aún no lo has usado en ningún entreno.")
        return parts.joined(separator: " ")
    }

    /// Cuántas rutinas y entrenos (guardados o en curso) usan un ejercicio.
    func exerciseUsage(_ id: String) -> (templates: Int, sessions: Int) {
        let templates = data.templates.filter { $0.exercises.contains { $0.exerciseID == id } }.count
        var sessions = data.sessions.filter { $0.exercises.contains { $0.exerciseID == id } }.count
        if activeSession?.exercises.contains(where: { $0.exerciseID == id }) == true { sessions += 1 }
        return (templates, sessions)
    }

    /// Crea o actualiza un ejercicio personal. Devuelve el ejercicio guardado,
    /// o nil si el nombre está vacío o repetido.
    @discardableResult
    func saveCustomExercise(_ input: Exercise) -> Exercise? {
        let existing = data.customExercises.firstIndex { $0.id == input.id }
        guard customExerciseProblem(name: input.name, excluding: existing == nil ? nil : input.id) == nil else { return nil }

        func clean(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
        var ex = input
        ex.name = clean(ex.name)
        ex.target = clean(ex.target).isEmpty ? ex.bodyPart.title : clean(ex.target)
        ex.secondary = ex.secondary.map(clean).filter { !$0.isEmpty }
        ex.instructions = ex.instructions.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        ex.isCustom = true
        ex.archived = nil

        if let i = existing {
            // Con entrenos registrados no se cambia la forma de medir: el historial dejaría de cuadrar.
            if exerciseUsage(ex.id).sessions > 0 { ex.mode = data.customExercises[i].mode }
            data.customExercises[i] = ex
        } else {
            if ex.id.isEmpty || exercise(ex.id) != nil { ex.id = "custom-\(UUID().uuidString)" }
            data.customExercises.append(ex)
        }
        return ex
    }

    /// Elimina un ejercicio personal. Lo quita de las rutinas; si ya hay entrenos con él,
    /// se archiva para que el historial conserve su nombre. Se puede deshacer.
    func deleteCustomExercise(_ id: String) {
        guard let i = data.customExercises.firstIndex(where: { $0.id == id }) else { return }
        let name = data.customExercises[i].name
        let inHistory = exerciseUsage(id).sessions > 0
        undoable("«\(name)» eliminado") {
            for t in data.templates.indices {
                data.templates[t].exercises.removeAll { $0.exerciseID == id }
            }
            if inHistory {
                data.customExercises[i].archived = true
            } else {
                data.customExercises.remove(at: i)
            }
        }
    }
}
