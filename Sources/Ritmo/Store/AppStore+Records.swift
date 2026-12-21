import Foundation

/// Un récord batido en un entreno: más peso que nunca o mejor 1RM estimado.
struct RecordHit: Identifiable, Hashable {
    enum Kind: Hashable { case weight, oneRM }
    var exerciseID: String
    var name: String
    var kind: Kind
    var weight: Double
    var reps: Int
    var oneRM: Double
    /// Mejor marca anterior en la misma medida (peso o 1RM).
    var previous: Double
    var id: String { exerciseID }

    var text: String {
        switch kind {
        case .weight: return "\(name): \(weight.clean) kg × \(reps) (antes \(previous.clean) kg)"
        case .oneRM: return "\(name): \(weight.clean) kg × \(reps) · 1RM est. \(Int(oneRM.rounded())) kg"
        }
    }
}

/// Mejor 1RM estimado de un ejercicio en una sesión.
struct OneRMPoint: Identifiable, Hashable {
    var date: Date
    var oneRM: Double
    var weight: Double
    var reps: Int
    var id: Date { date }
}

extension AppStore {
    /// 1RM estimado (Epley). Con más de 12 reps la estimación pierde sentido: se limita a 12.
    nonisolated static func oneRM(weight: Double, reps: Int) -> Double {
        guard weight > 0, reps > 0 else { return 0 }
        if reps == 1 { return weight }
        return weight * (1 + Double(min(reps, 12)) / 30)
    }

    private static func counts(_ set: SetLog) -> Bool {
        set.done && !set.isWarmup && set.weight > 0 && set.reps > 0
    }

    /// Series de trabajo de un ejercicio en el historial (sin la sesión indicada).
    private func historySets(_ exerciseID: String, excluding sessionID: UUID? = nil) -> [SetLog] {
        data.sessions.filter { $0.id != sessionID }
            .flatMap(\.exercises).filter { $0.exerciseID == exerciseID }
            .flatMap(\.sets).filter(Self.counts)
    }

    /// ¿Esta serie bate tus marcas? Solo cuenta si ya habías hecho el ejercicio antes
    /// y si supera también lo que llevas hecho hoy (para no avisar en cada serie).
    func isPR(exerciseID: String, set: SetLog, in session: WorkoutSession? = nil) -> Bool {
        guard Self.counts(SetLog(reps: set.reps, weight: set.weight, done: true, isWarmup: set.isWarmup)) else { return false }
        let past = historySets(exerciseID, excluding: session?.id)
        guard !past.isEmpty else { return false }
        let today = (session?.exercises ?? []).filter { $0.exerciseID == exerciseID }
            .flatMap(\.sets).filter { Self.counts($0) && $0.id != set.id }
        let pool = past + today
        let bestWeight = pool.map(\.weight).max() ?? 0
        let bestOneRM = pool.map { Self.oneRM(weight: $0.weight, reps: $0.reps) }.max() ?? 0
        return set.weight > bestWeight || Self.oneRM(weight: set.weight, reps: set.reps) > bestOneRM + 0.01
    }

    /// Récords batidos en una sesión frente a todo lo anterior a ella.
    func recordHits(in session: WorkoutSession) -> [RecordHit] {
        var hits: [RecordHit] = []
        var seen = Set<String>()
        for log in session.exercises where !seen.contains(log.exerciseID) {
            seen.insert(log.exerciseID)
            let sets = session.exercises.filter { $0.exerciseID == log.exerciseID }.flatMap(\.sets).filter(Self.counts)
            let past = data.sessions.filter { $0.id != session.id && $0.start < session.start }
                .flatMap(\.exercises).filter { $0.exerciseID == log.exerciseID }
                .flatMap(\.sets).filter(Self.counts)
            guard !sets.isEmpty, !past.isEmpty else { continue }
            let name = exercise(log.exerciseID)?.name ?? "Ejercicio"
            let pastWeight = past.map(\.weight).max() ?? 0
            let pastOneRM = past.map { Self.oneRM(weight: $0.weight, reps: $0.reps) }.max() ?? 0
            let heaviest = sets.max { ($0.weight, $0.reps) < ($1.weight, $1.reps) }!
            let strongest = sets.max { Self.oneRM(weight: $0.weight, reps: $0.reps) < Self.oneRM(weight: $1.weight, reps: $1.reps) }!
            let bestOneRM = Self.oneRM(weight: strongest.weight, reps: strongest.reps)
            if heaviest.weight > pastWeight {
                hits.append(RecordHit(exerciseID: log.exerciseID, name: name, kind: .weight, weight: heaviest.weight,
                                      reps: heaviest.reps, oneRM: Self.oneRM(weight: heaviest.weight, reps: heaviest.reps),
                                      previous: pastWeight))
            } else if bestOneRM > pastOneRM + 0.01 {
                hits.append(RecordHit(exerciseID: log.exerciseID, name: name, kind: .oneRM, weight: strongest.weight,
                                      reps: strongest.reps, oneRM: bestOneRM, previous: pastOneRM))
            }
        }
        return hits
    }

    /// Evolución del 1RM estimado: la mejor serie de cada sesión, de más antigua a más reciente.
    func oneRMHistory(for exerciseID: String) -> [OneRMPoint] {
        data.sessions.sorted { $0.start < $1.start }.compactMap { s in
            let sets = s.exercises.filter { $0.exerciseID == exerciseID }.flatMap(\.sets).filter(Self.counts)
            guard let best = sets.max(by: { Self.oneRM(weight: $0.weight, reps: $0.reps) < Self.oneRM(weight: $1.weight, reps: $1.reps) })
            else { return nil }
            return OneRMPoint(date: s.start, oneRM: Self.oneRM(weight: best.weight, reps: best.reps),
                              weight: best.weight, reps: best.reps)
        }
    }

    /// Peso propuesto para la próxima vez y por qué. Usa las reps objetivo de tu plantilla
    /// (o las de la última vez) y la regla de progresión de `overloadSuggestion`.
    func nextWeightAdvice(for exerciseID: String) -> (weight: Double, reason: String)? {
        guard let last = lastLog(for: exerciseID) else { return nil }
        let work = last.sets.filter { $0.done && !$0.isWarmup && $0.weight > 0 }
        guard let top = work.map(\.weight).max() else { return nil }
        let target = data.templates.flatMap(\.exercises).first { $0.exerciseID == exerciseID }?.reps
            ?? work.map(\.reps).min() ?? 0
        if let up = overloadSuggestion(for: exerciseID, targetReps: target) {
            return (up, "Completaste todas las series a \(target) reps: sube \(data.weightIncrement.clean) kg.")
        }
        return (top, "Mantén \(top.clean) kg hasta completar todas las series a \(target) reps.")
    }

    /// Récords batidos en los últimos `days` días (para destacarlos).
    func recentRecordExerciseIDs(days: Int = 7, now: Date = Date()) -> Set<String> {
        let from = now.adding(days: -days)
        return Set(data.sessions.filter { $0.start >= from }.flatMap { recordHits(in: $0) }.map(\.exerciseID))
    }
}
