import Foundation

/// Entreno y Salud: aviso de preparación baja, versión suave del entreno y
/// copia de los entrenos terminados en la app Salud.
extension AppStore {
    /// Por debajo de este valor la preparación se considera baja («Prioriza recuperar»).
    static let lowReadinessThreshold = 60

    // MARK: Preparación baja

    /// La preparación de hoy si es baja; nil si es buena o no hay datos de Salud.
    func lowReadinessToday(now: Date = Date()) -> Int? {
        guard let r = data.health?.readiness(on: now), r < Self.lowReadinessThreshold else { return nil }
        return r
    }

    /// Versión suave de un entreno: un 10 % menos de peso (redondeado al
    /// incremento de pesos) y una serie de trabajo menos en los ejercicios
    /// que tienen más de dos. Los calentamientos no se tocan.
    static func lightened(_ logs: [ExerciseLog], increment: Double) -> [ExerciseLog] {
        let step = increment > 0 ? increment : 0.5
        return logs.map { log in
            var l = log
            let work = l.sets.indices.filter { !l.sets[$0].isWarmup }
            if work.count > 2, let last = work.last { l.sets.remove(at: last) }
            for i in l.sets.indices where !l.sets[i].isWarmup && l.sets[i].weight > 0 {
                let w = l.sets[i].weight
                let lighter = (w * 0.9 / step).rounded() * step
                // Con pesos muy pequeños no se puede bajar sin quedarse en 0: se dejan igual.
                l.sets[i].weight = lighter < w && lighter > 0 ? lighter : w
            }
            return l
        }
    }

    // MARK: Copia en Salud

    private static var healthSyncRunning = false

    /// Entrenos de los últimos 7 días que aún no se han podido guardar en Salud.
    func workoutsPendingHealth(now: Date = Date()) -> [WorkoutSession] {
        data.sessions.filter { s in
            s.savedToHealth == false && (s.end ?? s.start) > now.adding(days: -7)
        }
    }

    /// Guarda en Salud los entrenos pendientes. No hace nada en modo memoria
    /// (diagnóstico y pruebas), sin Salud conectada o con la opción apagada.
    func syncWorkoutsToHealth() async {
        guard storage == .documents, data.healthLinked, data.saveWorkoutsToHealth,
              HealthService.isAvailable, !Self.healthSyncRunning else { return }
        // Evita que dos sincronizaciones a la vez guarden el mismo entreno dos veces.
        Self.healthSyncRunning = true
        defer { Self.healthSyncRunning = false }
        for s in workoutsPendingHealth() {
            guard await HealthService.saveWorkout(s) else { continue }
            if let i = data.sessions.firstIndex(where: { $0.id == s.id }) {
                // Apunte de la app (ya está en Salud): no cuenta como cambio tuyo.
                automaticChange { data.sessions[i].savedToHealth = true }
            }
        }
    }

    /// Activa o desactiva la copia de entrenos. Al activarla pide a iOS
    /// permiso de escritura (solo lo muestra la primera vez).
    func setSaveWorkoutsToHealth(_ on: Bool) async -> String? {
        data.saveWorkoutsToHealth = on
        guard on, data.healthLinked else { return nil }
        if let error = await HealthService.requestAuthorization(writeWorkouts: true) { return error }
        await syncWorkoutsToHealth()
        return nil
    }
}
