import Foundation
#if canImport(HealthKit)
import HealthKit
#endif

/// Datos de la app Salud (HealthKit). Lee sueño, pulso, VFC, pasos… y, si el
/// usuario lo permite, escribe los entrenos terminados (solo entrenos).
/// Necesita el entitlement `com.apple.developer.healthkit` y las claves
/// NSHealthShareUsageDescription y NSHealthUpdateUsageDescription del Info.plist.
@MainActor
enum HealthService {
    static var isAvailable: Bool {
        #if canImport(HealthKit)
        return HKHealthStore.isHealthDataAvailable()
        #else
        return false
        #endif
    }

    #if canImport(HealthKit)
    private static let store = HKHealthStore()

    private static var readTypes: Set<HKObjectType> {
        var set: Set<HKObjectType> = [HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!, HKObjectType.workoutType()]
        for id in [HKQuantityTypeIdentifier.stepCount, .activeEnergyBurned, .restingHeartRate,
                   .heartRateVariabilitySDNN, .bodyMass, .vo2Max] {
            if let t = HKObjectType.quantityType(forIdentifier: id) { set.insert(t) }
        }
        return set
    }
    #endif

    /// Pide permiso de lectura (y de escritura de entrenos si `writeWorkouts`).
    /// Devuelve nil si va bien o un mensaje si no.
    static func requestAuthorization(writeWorkouts: Bool = false) async -> String? {
        #if canImport(HealthKit)
        guard isAvailable else { return "Este dispositivo no tiene la app Salud." }
        do {
            let share: Set<HKSampleType> = writeWorkouts ? [HKObjectType.workoutType()] : []
            try await store.requestAuthorization(toShare: share, read: readTypes)
            return nil
        } catch {
            return "No se pudo pedir acceso a Salud. Si instalaste Life OS con una cuenta gratuita, puede que la firma no incluya el permiso de HealthKit. (\(error.localizedDescription))"
        }
        #else
        return "La app Salud no está disponible."
        #endif
    }

    /// ¿Ha permitido el usuario que Life OS escriba entrenos en Salud?
    static var canWriteWorkouts: Bool {
        #if canImport(HealthKit)
        return isAvailable && store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized
        #else
        return false
        #endif
    }

    /// Guarda un entreno terminado como «Entrenamiento de fuerza tradicional».
    /// Devuelve true si quedó guardado.
    static func saveWorkout(_ session: WorkoutSession) async -> Bool {
        #if canImport(HealthKit)
        guard canWriteWorkouts, let end = session.end, end > session.start else { return false }
        let config = HKWorkoutConfiguration()
        config.activityType = .traditionalStrengthTraining
        config.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        do {
            try await builder.beginCollection(at: session.start)
            try await builder.addMetadata([
                HKMetadataKeyExternalUUID: session.id.uuidString,
                HKMetadataKeyIndoorWorkout: true,
                "LifeOSNombre": session.name,
                "LifeOSSeries": session.completedSets,
                "LifeOSVolumenKg": Int(session.volume),
            ])
            try await builder.endCollection(at: end)
            return try await builder.finishWorkout() != nil
        } catch {
            return false
        }
        #else
        return false
        #endif
    }

    /// Lee los últimos `days` días. Si el usuario denegó algún dato, ese campo
    /// simplemente queda vacío (iOS no dice qué se denegó).
    static func fetchSnapshot(days: Int = 30) async -> HealthSnapshot {
        var snap = HealthSnapshot()
        #if canImport(HealthKit)
        let cal = Calendar.app
        let end = Date()
        let start = cal.startOfDay(for: end.adding(days: -(days - 1)))

        async let steps = dailySum(.stepCount, unit: .count(), from: start, to: end)
        async let kcal = dailySum(.activeEnergyBurned, unit: .kilocalorie(), from: start, to: end)
        async let rhr = dailyAverage(.restingHeartRate, unit: HKUnit.count().unitDivided(by: .minute()), from: start, to: end)
        async let hrv = dailyAverage(.heartRateVariabilitySDNN, unit: .secondUnit(with: .milli), from: start, to: end)
        async let sleep = sleepMinutesByDay(from: start.adding(days: -1), to: end)
        async let weights = samples(.bodyMass, unit: .gramUnit(with: .kilo), from: end.adding(days: -40), to: end)
        async let vo2 = samples(.vo2Max, unit: HKUnit(from: "ml/kg*min"), from: end.adding(days: -90), to: end)

        let (s, k, r, h, sl, w, v) = await (steps, kcal, rhr, hrv, sleep, weights, vo2)
        snap.days = (0..<days).map { i in
            let day = start.adding(days: i)
            let key = DayKey.of(day)
            return HealthDay(date: day, steps: Int(s[key] ?? 0), sleepMinutes: sl[key] ?? 0,
                             activeKcal: Int(k[key] ?? 0), restingHR: r[key], hrv: h[key])
        }
        snap.weightKg = w.last?.1
        if let first = w.first?.1, let last = w.last?.1, w.count > 1 { snap.weightDelta30 = last - first }
        snap.vo2Max = v.last?.1
        #endif
        snap.updated = Date()
        return snap
    }

    #if canImport(HealthKit)
    private static func collection(_ id: HKQuantityTypeIdentifier, options: HKStatisticsOptions,
                                   from start: Date, to end: Date) async -> HKStatisticsCollection? {
        guard let type = HKObjectType.quantityType(forIdentifier: id) else { return nil }
        return await withCheckedContinuation { cont in
            let q = HKStatisticsCollectionQuery(quantityType: type,
                                                quantitySamplePredicate: HKQuery.predicateForSamples(withStart: start, end: end),
                                                options: options, anchorDate: start,
                                                intervalComponents: DateComponents(day: 1))
            q.initialResultsHandler = { _, result, _ in cont.resume(returning: result) }
            store.execute(q)
        }
    }

    private static func dailySum(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from start: Date, to end: Date) async -> [String: Double] {
        guard let c = await collection(id, options: .cumulativeSum, from: start, to: end) else { return [:] }
        var out: [String: Double] = [:]
        c.enumerateStatistics(from: start, to: end) { stat, _ in
            if let v = stat.sumQuantity()?.doubleValue(for: unit) { out[DayKey.of(stat.startDate)] = v }
        }
        return out
    }

    private static func dailyAverage(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from start: Date, to end: Date) async -> [String: Double] {
        guard let c = await collection(id, options: .discreteAverage, from: start, to: end) else { return [:] }
        var out: [String: Double] = [:]
        c.enumerateStatistics(from: start, to: end) { stat, _ in
            if let v = stat.averageQuantity()?.doubleValue(for: unit) { out[DayKey.of(stat.startDate)] = v }
        }
        return out
    }

    private static func samples(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from start: Date, to end: Date) async -> [(Date, Double)] {
        guard let type = HKObjectType.quantityType(forIdentifier: id) else { return [] }
        return await withCheckedContinuation { cont in
            let q = HKSampleQuery(sampleType: type, predicate: HKQuery.predicateForSamples(withStart: start, end: end),
                                  limit: HKObjectQueryNoLimit,
                                  sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]) { _, s, _ in
                let values = (s as? [HKQuantitySample] ?? []).map { ($0.startDate, $0.quantity.doubleValue(for: unit)) }
                cont.resume(returning: values)
            }
            store.execute(q)
        }
    }

    /// Minutos dormidos por noche, asignados al día en que te despiertas.
    private static func sleepMinutesByDay(from start: Date, to end: Date) async -> [String: Int] {
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return [:] }
        let asleep: Set<Int> = [HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
                                HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                                HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                                HKCategoryValueSleepAnalysis.asleepREM.rawValue]
        return await withCheckedContinuation { cont in
            let q = HKSampleQuery(sampleType: type, predicate: HKQuery.predicateForSamples(withStart: start, end: end),
                                  limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, s, _ in
                // Minutos por día y por fuente (iPhone, reloj…); nos quedamos con la
                // fuente que más registra para no contar dos veces la misma noche.
                var bySource: [String: [String: Int]] = [:]
                for sample in (s as? [HKCategorySample] ?? []) where asleep.contains(sample.value) {
                    // Lo dormido después de las 18:00 cuenta para el día siguiente.
                    let wake = sample.endDate
                    let key = DayKey.of(Calendar.app.component(.hour, from: wake) >= 18 ? wake.adding(days: 1) : wake)
                    let src = sample.sourceRevision.source.bundleIdentifier
                    bySource[key, default: [:]][src, default: 0] += Int(sample.endDate.timeIntervalSince(sample.startDate) / 60)
                }
                cont.resume(returning: bySource.mapValues { $0.values.max() ?? 0 })
            }
            store.execute(q)
        }
    }
    #endif
}
