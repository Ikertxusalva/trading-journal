import AppIntents
import Foundation
import Ritmo

// Frases de Siri y Atajos de Life OS. Las órdenes viven en la librería Ritmo
// (Sources/Ritmo/Intents); iOS solo lee las frases del objetivo de la app.

struct LifeOSShortcuts: AppShortcutsProvider {
    static var shortcutTileColor: ShortcutTileColor = .teal

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: MarkHabitIntent(),
            phrases: [
                "Marca \(\.$habit) en \(.applicationName)",
                "He hecho \(\.$habit) en \(.applicationName)",
                "Marca un hábito en \(.applicationName)",
            ],
            shortTitle: "Marcar hábito",
            systemImageName: "checkmark.circle.fill")
        AppShortcut(
            intent: StartWorkoutIntent(),
            phrases: [
                "Empieza mi entreno en \(.applicationName)",
                "Empieza \(\.$routine) en \(.applicationName)",
                "Entrenar con \(.applicationName)",
            ],
            shortTitle: "Empezar entreno",
            systemImageName: "dumbbell.fill")
        AppShortcut(
            intent: SleepSummaryIntent(),
            phrases: [
                "¿Cómo he dormido en \(.applicationName)?",
                "Mi sueño en \(.applicationName)",
                "Mi preparación en \(.applicationName)",
            ],
            shortTitle: "¿Cómo he dormido?",
            systemImageName: "moon.zzz.fill")
        AppShortcut(
            intent: DaySummaryIntent(),
            phrases: [
                "¿Qué me queda hoy en \(.applicationName)?",
                "Mi día en \(.applicationName)",
            ],
            shortTitle: "¿Qué me queda hoy?",
            systemImageName: "checklist")
    }
}

/// La librería no ve `LifeOSShortcuts`; lo llama por su nombre para que Siri
/// aprenda los nombres de tus hábitos y rutinas cuando cambian.
@objc(LifeOSShortcutsUpdater)
final class LifeOSShortcutsUpdater: NSObject {
    @objc static func update() { LifeOSShortcuts.updateAppShortcutParameters() }
}
