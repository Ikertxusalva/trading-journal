import Foundation
#if canImport(WidgetKit)
import WidgetKit
#endif

// MARK: - Widgets
//
// La app escribe un resumen del día para los widgets cada vez que guarda, y
// aplica lo que hayas marcado desde un widget al volver a abrirse.

extension AppStore {
    /// Resumen del día tal como lo muestran los widgets.
    func widgetSnapshot(now: Date = Date()) -> WidgetSnapshot {
        let daySummary = self.summary(for: now)
        let tomorrow = now.adding(days: 1)

        func items(_ list: [AgendaItem]) -> [WidgetSnapshot.Item] {
            list.compactMap { item in
                guard item.time != nil else { return nil }
                let kind: String = switch item.kind {
                case .event: "event"
                case .workout: "workout"
                case .routine: "routine"
                case .reminder: "reminder"
                }
                return WidgetSnapshot.Item(id: item.id.uuidString, title: item.title, time: WidgetSnapshot.stamp(item.time), end: WidgetSnapshot.stamp(item.end),
                                           kind: kind, colorIndex: item.colorIndex, done: item.done)
            }
        }
        let timeline = (items(self.agenda(on: now)) + items(self.agenda(on: tomorrow)))
            .sorted { ($0.time ?? .distantFuture) < ($1.time ?? .distantFuture) }

        let habits = data.habits
            .filter { isHabitDue($0, on: now) }
            .map { h in
                WidgetSnapshot.HabitItem(id: h.id.uuidString, name: h.name, icon: h.icon, colorIndex: h.colorIndex,
                                         value: habitValue(h, on: now), target: max(h.target, 1), streak: habitStreak(h))
            }

        // Próximo entreno: el primero que toca desde hoy (si hoy ya está hecho, el siguiente).
        var workout = WidgetSnapshot.Workout()
        let doneToday = data.sessions.contains { $0.start.isSameDay(now) }
        workout.doneToday = doneToday
        for offset in 0..<7 {
            let date = now.adding(days: offset)
            if offset == 0 && doneToday { continue }
            if let t = data.templates.first(where: { $0.weekdays.contains(date.weekday) }) {
                workout.nextName = t.name
                workout.nextEmoji = t.emoji
                let hour = self.agenda(on: date).first { $0.kind == .workout }?.time
                let start: Date = hour ?? date.startOfDay
                workout.nextDate = WidgetSnapshot.stamp(start)
                break
            }
        }
        workout.weekDone = workoutsThisWeek()
        workout.weekGoal = max(data.weeklyWorkoutGoal, 1)
        workout.streakWeeks = workoutStreakWeeks()
        if let r = readinessToday() {
            workout.readiness = r
            workout.readinessLabel = HealthSnapshot.readinessLabel(r)
        }

        // Sueño: la noche más reciente con datos (hoy o ayer).
        var sleep: WidgetSnapshot.Sleep?
        if let h = data.health,
           let night = [now, now.adding(days: -1)].lazy.compactMap({ d in h.day(d).flatMap { $0.sleepMinutes > 0 ? $0 : nil } }).first {
            let score = h.sleepScore(on: night.date)
            let r = h.readiness(on: night.date)
            sleep = WidgetSnapshot.Sleep(
                score: score, label: score.map(HealthSnapshot.sleepScoreLabel), minutes: night.sleepMinutes,
                bedtime: WidgetSnapshot.stamp(night.bedtime), wakeTime: WidgetSnapshot.stamp(night.wakeTime),
                deep: night.sleepDeep, rem: night.sleepREM, core: night.sleepCore, awake: night.sleepAwake,
                readiness: r, readinessLabel: r.map(HealthSnapshot.readinessLabel))
        }

        return WidgetSnapshot(
            generatedAt: WidgetSnapshot.stamp(now), dayKey: WidgetSnapshot.key(now), userName: data.userName,
            doneCount: daySummary.done, totalCount: daySummary.total,
            habitsDone: daySummary.habitsDone, habitsTotal: daySummary.habitsTotal,
            tasksDone: daySummary.tasksDone, tasksTotal: daySummary.tasksTotal,
            water: daySummary.water, waterGoal: data.waterGoal,
            agenda: timeline, habits: habits, workout: workout, sleep: sleep)
    }

    /// Escribe el resumen para los widgets y les pide que se actualicen.
    /// Solo con datos reales (nunca en pruebas ni en el diagnóstico).
    func publishWidgets() {
        // Con un problema al abrir sin resolver, los widgets se quedan con lo último bueno.
        guard storage == .documents, Self.widgetsMayChange(problem: dataProblem) else { return }
        let snapshot = widgetSnapshot()
        guard snapshot != lastWidgetSnapshot else { return }
        lastWidgetSnapshot = snapshot
        if WidgetShared.write(snapshot) {
            #if canImport(WidgetKit)
            WidgetCenter.shared.reloadAllTimelines()
            #endif
        }
    }

    /// Aplica lo que marcaste en los widgets mientras la app estaba cerrada.
    func applyWidgetActions() {
        // Las marcas hechas en los widgets esperan (sin borrarse) a que se resuelva el problema.
        guard storage == .documents, Self.widgetsMayChange(problem: dataProblem) else { return }
        let actions = WidgetShared.readActions()
        guard !actions.isEmpty else { return }
        applyWidgetActions(actions)
        WidgetShared.writeActions([])
    }

    /// Lógica de aplicar acciones (separada para poder probarla en memoria).
    @discardableResult
    func applyWidgetActions(_ actions: [WidgetPendingAction]) -> Int {
        var applied = 0
        for action in actions {
            guard let index = data.habits.firstIndex(where: { $0.id.uuidString == action.habitID }) else { continue }
            data.habits[index].log[action.dayKey] = max(0, action.value)
            applied += 1
        }
        return applied
    }
}
