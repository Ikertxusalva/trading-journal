#if os(iOS)
import AppIntents
import WidgetKit

/// Botón de los widgets para marcar (o desmarcar) un hábito sin abrir la app.
/// Se ejecuta en la extensión de widgets: cambia el resumen compartido y deja
/// la acción para que Ritmo la aplique a tus datos al abrirse.
struct ToggleHabitIntent: AppIntent {
    static var title: LocalizedStringResource = "Marcar hábito"
    static var description = IntentDescription("Marca o desmarca un hábito de hoy en Ritmo.")
    static var isDiscoverable: Bool = false

    @Parameter(title: "Hábito")
    var habitID: String

    @Parameter(title: "Día")
    var dayKey: String

    init() {}

    init(habitID: String, dayKey: String) {
        self.habitID = habitID
        self.dayKey = dayKey
    }

    func perform() async throws -> some IntentResult {
        WidgetShared.toggleHabit(id: habitID, dayKey: dayKey)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
#endif
