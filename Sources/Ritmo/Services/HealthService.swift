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
                   .heartRateVariabilitySDNN, .bodyMass, .vo2Max,
                   // Sueño y corazón (Apple Watch y pulseras que escriben en Salud).
                   .heartRate, .walkingHeartRateAverage, .heartRateRecoveryOneMinute,
                   .oxygenSaturation, .respiratoryRate, .appleSleepingWristTemperature] {
            if let t = HKObjectType.quantityType(forIdentifier: id) { set.insert(t) }
        }
        for id in [HKCategoryTypeIdentifier.highHeartRateEvent, .lowHeartRateEvent, .irregularHeartRhythmEvent] {
            if let t = HKObjectType.categoryType(forIdentifier: id) { set.insert(t) }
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
        async let sleep = sleepByDay(from: start.adding(days: -1), to: end)
        async let weights = samples(.bodyMass, unit: .gramUnit(with: .kilo), from: end.adding(days: -40), to: end)
        async let vo2 = samples(.vo2Max, unit: HKUnit(from: "ml/kg*min"), from: end.adding(days: -90), to: end)
        let bpm = HKUnit.count().unitDivided(by: .minute())
        async let heart = dailyStats(.heartRate, unit: bpm, from: start, to: end)
        async let walking = dailyAverage(.walkingHeartRateAverage, unit: bpm, from: start, to: end)
        async let recovery = dailyAverage(.heartRateRecoveryOneMinute, unit: bpm, from: start, to: end)
        async let spo2 = dailyAverage(.oxygenSaturation, unit: .percent(), from: start, to: end)
        async let resp = dailyAverage(.respiratoryRate, unit: bpm, from: start, to: end)
        async let temp = dailyAverage(.appleSleepingWristTemperature, unit: .degreeCelsius(), from: start, to: end)
        async let events = heartEvents(from: start, to: end)
        async let devices = deviceNames()

        let (s, k, r, h, sl, w, v) = await (steps, kcal, rhr, hrv, sleep, weights, vo2)
        let (hr, wk, rc, ox, rs, tp) = await (heart, walking, recovery, spo2, resp, temp)
        snap.days = (0..<days).map { i in
            let day = start.adding(days: i)
            let key = DayKey.of(day)
            let night = sl[key]
            var d = HealthDay(date: day, steps: Int(s[key] ?? 0), sleepMinutes: night?.asleep ?? 0,
                              activeKcal: Int(k[key] ?? 0), restingHR: r[key], hrv: h[key])
            d.sleepDeep = night?.deep; d.sleepREM = night?.rem; d.sleepCore = night?.core
            d.sleepAwake = night?.awake; d.bedtime = night?.start; d.wakeTime = night?.end
            d.heartAvg = hr[key]?.avg; d.heartMin = hr[key]?.min; d.heartMax = hr[key]?.max
            d.walkingHR = wk[key]; d.hrRecovery = rc[key]
            d.spo2 = ox[key].map { $0 * 100 }; d.respiratoryRate = rs[key]; d.wristTemp = tp[key]
            return d
        }
        snap.heartEvents = await events
        let names = await devices
        snap.devices = names.isEmpty ? nil : names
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

    private static func dailyStats(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from start: Date, to end: Date) async -> [String: (avg: Double, min: Double, max: Double)] {
        guard let c = await collection(id, options: [.discreteAverage, .discreteMin, .discreteMax], from: start, to: end) else { return [:] }
        var out: [String: (avg: Double, min: Double, max: Double)] = [:]
        c.enumerateStatistics(from: start, to: end) { stat, _ in
            if let a = stat.averageQuantity()?.doubleValue(for: unit),
               let lo = stat.minimumQuantity()?.doubleValue(for: unit),
               let hi = stat.maximumQuantity()?.doubleValue(for: unit) {
                out[DayKey.of(stat.startDate)] = (a, lo, hi)
            }
        }
        return out
    }

    private static func count(_ id: HKCategoryTypeIdentifier, from start: Date, to end: Date) async -> Int {
        guard let type = HKObjectType.categoryType(forIdentifier: id) else { return 0 }
        return await withCheckedContinuation { cont in
            let q = HKSampleQuery(sampleType: type, predicate: HKQuery.predicateForSamples(withStart: start, end: end),
                                  limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, s, _ in
                cont.resume(returning: s?.count ?? 0)
            }
            store.execute(q)
        }
    }

    private static func heartEvents(from start: Date, to end: Date) async -> HeartEvents {
        async let hi = count(.highHeartRateEvent, from: start, to: end)
        async let lo = count(.lowHeartRateEvent, from: start, to: end)
        async let irr = count(.irregularHeartRhythmEvent, from: start, to: end)
        return await HeartEvents(high: hi, low: lo, irregular: irr)
    }

    /// Nombres de las apps y aparatos que han guardado pulso o sueño en Salud.
    private static func deviceNames() async -> [String] {
        var names: Set<String> = []
        for type in [HKObjectType.quantityType(forIdentifier: .heartRate), HKObjectType.categoryType(forIdentifier: .sleepAnalysis)]
            .compactMap({ $0 as HKSampleType? }) {
            let found: Set<String> = await withCheckedContinuation { cont in
                let q = HKSourceQuery(sampleType: type, samplePredicate: nil) { _, sources, _ in
                    cont.resume(returning: Set((sources ?? []).map(\.name)))
                }
                store.execute(q)
            }
            names.formUnion(found)
        }
        return names.sorted()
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

    struct Night {
        var asleep = 0, deep = 0, rem = 0, core = 0, awake = 0
        var start: Date?, end: Date?
    }

    /// Sueño por noche (asignado al día en que te despiertas), con fases si las hay.
    /// Si varias fuentes registran la misma noche (iPhone, reloj, pulsera…),
    /// se usa la que más sueño registra para no contar dos veces.
    private static func sleepByDay(from start: Date, to end: Date) async -> [String: Night] {
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return [:] }
        return await withCheckedContinuation { cont in
            let q = HKSampleQuery(sampleType: type, predicate: HKQuery.predicateForSamples(withStart: start, end: end),
                                  limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, s, _ in
                var bySource: [String: [String: Night]] = [:]
                for sample in (s as? [HKCategorySample] ?? []) {
                    guard let value = HKCategoryValueSleepAnalysis(rawValue: sample.value), value != .inBed else { continue }
                    // Lo dormido después de las 18:00 cuenta para el día siguiente.
                    let wake = sample.endDate
                    let key = DayKey.of(Calendar.app.component(.hour, from: wake) >= 18 ? wake.adding(days: 1) : wake)
                    let src = sample.sourceRevision.source.bundleIdentifier
                    let mins = Int(sample.endDate.timeIntervalSince(sample.startDate) / 60)
                    var n = bySource[key, default: [:]][src] ?? Night()
                    switch value {
                    case .awake: n.awake += mins
                    case .asleepDeep: n.deep += mins; n.asleep += mins
                    case .asleepREM: n.rem += mins; n.asleep += mins
                    case .asleepCore: n.core += mins; n.asleep += mins
                    default: n.asleep += mins
                    }
                    if value != .awake {
                        n.start = min(n.start ?? sample.startDate, sample.startDate)
                        n.end = max(n.end ?? sample.endDate, sample.endDate)
                    }
                    bySource[key, default: [:]][src] = n
                }
                cont.resume(returning: bySource.compactMapValues { $0.values.max { $0.asleep < $1.asleep } })
            }
            store.execute(q)
        }
    }
    #endif
}
