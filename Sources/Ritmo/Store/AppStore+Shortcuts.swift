import Foundation

// MARK: - Lógica de Siri y Atajos
//
// Lo que hacen las órdenes de Sources/Ritmo/Intents, separado para poder
// probarlo sin Siri.

extension AppStore {
    /// Marca un hábito de hoy como hecho (no lo desmarca si ya lo estaba) y
    /// devuelve lo que responde Siri. nil si el hábito no existe.
    @discardableResult
    func completeHabitFromShortcut(id: UUID, now: Date = Date()) -> String? {
        guard let i = data.habits.firstIndex(where: { $0.id == id }) else { return nil }
        let habit = data.habits[i]
        let key = DayKey.of(now)
        let current = habit.log[key] ?? 0
        let target = max(habit.target, 1)
        if current >= target {
            return "«\(habit.name)» ya estaba hecho hoy. \(streakText(data.habits[i]))"
        }
        switch habit.kind {
        case .check, .minutes: data.habits[i].log[key] = target
        case .count: data.habits[i].log[key] = current + 1
        }
        saveNow()
        let updated = data.habits[i]
        let value = updated.log[key] ?? 0
        if value < target {
            return "Apuntado: «\(habit.name)» \(value) de \(target)."
        }
        return "Hecho: «\(habit.name)». \(streakText(updated))"
    }

    private func streakText(_ habit: Habit) -> String {
        let s = habitStreak(habit)
        return s > 1 ? "Llevas \(s) días seguidos." : "¡Sigue así!"
    }

    /// Empieza un entreno (la rutina elegida o la que toca hoy) y pide abrir
    /// Entreno. Devuelve lo que responde Siri.
    @discardableResult
    func startWorkoutFromShortcut(templateID: UUID?, now: Date = Date()) -> String {
        requestedTab = .workout
        if let active = activeSession {
            openActiveWorkout = true
            return "Ya tienes «\(active.name)» en curso."
        }
        let template = templateID.flatMap { id in data.templates.first { $0.id == id } }
            ?? data.templates.first { $0.weekdays.contains(now.weekday) }
        startWorkout(from: template)
        openActiveWorkout = activeSession != nil
        return template.map { "Empieza «\($0.name)». ¡A por ello!" } ?? "Empieza un entreno libre."
    }

    /// «Anoche dormiste 7 h 18 min…» para Siri.
    func sleepSummaryText(now: Date = Date()) -> String {
        guard let h = data.health,
              let night = [now, now.adding(days: -1)].compactMap({ d in h.day(d).flatMap { $0.sleepMinutes > 0 ? $0 : nil } }).first
        else { return "No tengo datos de sueño de anoche. Conecta la app Salud en Life OS." }
        let m = night.sleepMinutes
        var parts = ["Anoche dormiste \(m / 60) h \(m % 60) min."]
        if let score = h.sleepScore(on: night.date) {
            parts.append("Tu sueño: \(score) de 100, \(HealthSnapshot.sleepScoreLabel(score).lowercased()).")
        }
        if let r = h.readiness(on: night.date) {
            parts.append("Preparación \(r): \(HealthSnapshot.readinessLabel(r).lowercased()).")
        }
        if let w = h.nightSignalWarning(on: night.date) { parts.append("Ojo: \(w.lowercased()) sobre tu media.") }
        return parts.joined(separator: " ")
    }

    /// «Te quedan 4 cosas…» para Siri.
    func daySummaryText(now: Date = Date()) -> String {
        let s = summary(for: now)
        var parts: [String] = []
        if s.total == 0 {
            parts.append("Hoy no tienes nada planificado.")
        } else if s.remaining == 0 {
            parts.append("Has hecho todo lo de hoy: \(s.done) de \(s.total). ¡Buen trabajo!")
        } else {
            parts.append("Te \(s.remaining == 1 ? "queda 1 cosa" : "quedan \(s.remaining) cosas") de \(s.total).")
            if s.habitsTotal > s.habitsDone {
                parts.append("Hábitos: \(s.habitsDone) de \(s.habitsTotal).")
            }
        }
        if let next = nextUp(now: now), let t = next.time {
            parts.append("Lo siguiente: \(next.title) a las \(t.timeString).")
        }
        return parts.joined(separator: " ")
    }
}

extension AppStore {
    /// Pide a Siri que vuelva a leer tus hábitos y rutinas (las frases viven en
    /// la app, Runner/Shortcuts.swift; si no están, no hace nada).
    nonisolated static func updateShortcutParameters() {
        guard let updater = NSClassFromString("LifeOSShortcutsUpdater") as? NSObject.Type else { return }
        _ = updater.perform(NSSelectorFromString("update"))
    }
}
