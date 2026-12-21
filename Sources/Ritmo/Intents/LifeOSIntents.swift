#if os(iOS)
import AppIntents
import Foundation

// MARK: - Siri, Atajos y botón de acción
//
// Órdenes de Life OS que puedes decirle a Siri, usar en la app Atajos o poner
// en el botón de acción: marcar un hábito, empezar un entreno, preguntar cómo
// has dormido y qué te queda hoy. Se ejecutan dentro de la app (con tus datos
// reales) aunque no esté abierta.

// Las frases de Siri (`AppShortcutsProvider`) viven en la app
// (Runner/Shortcuts.swift), porque iOS solo las lee del objetivo de la app;
// por eso estas órdenes son públicas.

// MARK: Entidades

public struct HabitEntity: AppEntity {
    public static var typeDisplayRepresentation: TypeDisplayRepresentation = "Hábito"
    public static var defaultQuery = HabitQuery()

    public var id: UUID
    public var name: String

    public var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

public struct HabitQuery: EntityStringQuery {
    public init() {}
    @MainActor public func entities(for identifiers: [UUID]) async throws -> [HabitEntity] {
        AppStore.live.data.habits.filter { identifiers.contains($0.id) }.map { HabitEntity(id: $0.id, name: $0.name) }
    }

    @MainActor public func entities(matching string: String) async throws -> [HabitEntity] {
        AppStore.live.data.habits
            .filter { $0.name.localizedStandardContains(string) }
            .map { HabitEntity(id: $0.id, name: $0.name) }
    }

    @MainActor public func suggestedEntities() async throws -> [HabitEntity] {
        AppStore.live.data.habits.map { HabitEntity(id: $0.id, name: $0.name) }
    }
}

public struct RoutineEntity: AppEntity {
    public static var typeDisplayRepresentation: TypeDisplayRepresentation = "Rutina de entreno"
    public static var defaultQuery = RoutineQuery()

    public var id: UUID
    public var name: String

    public var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

public struct RoutineQuery: EntityStringQuery {
    public init() {}
    @MainActor public func entities(for identifiers: [UUID]) async throws -> [RoutineEntity] {
        AppStore.live.data.templates.filter { identifiers.contains($0.id) }.map { RoutineEntity(id: $0.id, name: $0.name) }
    }

    @MainActor public func entities(matching string: String) async throws -> [RoutineEntity] {
        AppStore.live.data.templates
            .filter { $0.name.localizedStandardContains(string) }
            .map { RoutineEntity(id: $0.id, name: $0.name) }
    }

    @MainActor public func suggestedEntities() async throws -> [RoutineEntity] {
        AppStore.live.data.templates.map { RoutineEntity(id: $0.id, name: $0.name) }
    }
}

// MARK: Órdenes

public struct MarkHabitIntent: AppIntent {
    public static var title: LocalizedStringResource = "Marcar hábito"
    public static var description = IntentDescription("Marca como hecho un hábito de hoy en Life OS.")

    @Parameter(title: "Hábito", requestValueDialog: "¿Qué hábito marco?")
    public var habit: HabitEntity

    public static var parameterSummary: some ParameterSummary { Summary("Marcar \(\.$habit)") }

    public init() {}
    public init(habit: HabitEntity) { self.habit = habit }

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = AppStore.live
        guard let text = store.completeHabitFromShortcut(id: habit.id) else {
            return .result(dialog: "No encuentro ese hábito en Life OS.")
        }
        return .result(dialog: "\(text)")
    }
}

public struct StartWorkoutIntent: AppIntent {
    public static var title: LocalizedStringResource = "Empezar entreno"
    public static var description = IntentDescription("Abre Life OS y empieza un entreno. Sin rutina elegida, empieza la que toca hoy.")
    public static var openAppWhenRun = true

    @Parameter(title: "Rutina")
    public var routine: RoutineEntity?

    public static var parameterSummary: some ParameterSummary { Summary("Empezar \(\.$routine)") }

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let name = AppStore.live.startWorkoutFromShortcut(templateID: routine?.id)
        return .result(dialog: "\(name)")
    }
}

public struct SleepSummaryIntent: AppIntent {
    public static var title: LocalizedStringResource = "¿Cómo he dormido?"
    public static var description = IntentDescription("Tu sueño de anoche, su puntuación y tu preparación de hoy.")

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = AppStore.live
        await store.refreshHealth()
        return .result(dialog: "\(store.sleepSummaryText())")
    }
}

public struct DaySummaryIntent: AppIntent {
    public static var title: LocalizedStringResource = "¿Qué me queda hoy?"
    public static var description = IntentDescription("Lo que te queda por hacer hoy y lo siguiente en tu agenda.")

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: "\(AppStore.live.daySummaryText())")
    }
}

#endif
