#if canImport(ActivityKit) && os(iOS)
import ActivityKit
import Foundation

/// Arranca, actualiza y termina las actividades en directo de Life OS.
/// En las pruebas (avisos en silencio) no hace nada.
@MainActor
enum LiveActivities {
    typealias Attributes = LifeOSActivityAttributes
    typealias State = LifeOSActivityAttributes.ContentState

    /// Último estado enviado por tipo (para no actualizar si nada cambió).
    private static var lastState: [Attributes.Kind: State] = [:]

    private static var enabled: Bool {
        !NotificationService.isMuted && NotificationService.isAvailable
            && ActivityAuthorizationInfo().areActivitiesEnabled
    }

    private static func current(_ kind: Attributes.Kind) -> Activity<Attributes>? {
        Activity<Attributes>.activities.first { $0.attributes.kind == kind }
    }

    /// Muestra (o actualiza) la actividad de un tipo; nil la termina.
    static func show(_ kind: Attributes.Kind, _ state: State?) {
        guard enabled else { return }
        guard let state else {
            lastState[kind] = nil
            let activity = current(kind)
            Task { await activity?.end(nil, dismissalPolicy: .immediate) }
            return
        }
        guard lastState[kind] != state else { return }
        lastState[kind] = state
        let content = ActivityContent(state: state, staleDate: nil)
        if let activity = current(kind) {
            Task { await activity.update(content) }
        } else {
            _ = try? Activity.request(attributes: Attributes(kind: kind), content: content, pushType: nil)
        }
    }

    // MARK: Contenido

    /// Estado del entreno: cuenta atrás del descanso si lo hay; si no, tiempo transcurrido.
    static func workoutState(_ session: WorkoutSession, restEnd: Date?, nextExercise: String?) -> State {
        let sets = session.exercises.flatMap(\.sets)
        let done = sets.filter(\.done).count
        let progress = sets.isEmpty ? nil : Double(done) / Double(sets.count)
        let resting = restEnd.map { $0 > Date() } ?? false
        var subtitle = "\(done) de \(sets.count) series"
        if let nextExercise { subtitle = resting ? "Siguiente: \(nextExercise)" : nextExercise }
        return State(title: session.name, subtitle: subtitle, start: session.start,
                     end: resting ? restEnd : nil, countdownLabel: resting ? "Descanso" : nil, progress: progress)
    }

    static func focusState(start: Date, end: Date) -> State {
        State(title: "Foco", subtitle: "Sin distracciones", start: start, end: end, countdownLabel: "Quedan", progress: nil)
    }

    static func detoxState(_ session: DetoxSession) -> State {
        let goalEnd = session.start.addingTimeInterval(Double(session.goalMinutes * 60))
        let reached = goalEnd <= Date()
        return State(title: "Desconexión", subtitle: reached ? "Objetivo cumplido" : "Objetivo \(session.goalMinutes) min",
                     start: session.start, end: reached ? nil : goalEnd,
                     countdownLabel: reached ? nil : "Quedan", progress: nil)
    }
}
#endif
