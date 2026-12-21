import Foundation

/// Métricas derivadas de un día de uso, listas para pintar.
struct DetoxSummary {
    var total: Int
    var productive: Int
    var neutral: Int
    var unproductive: Int
    var pickups: Int
    var firstPickup: Date?
    /// Segundos del día transcurridos (o 24 h si es un día pasado).
    var elapsed: Int
    var detoxSeconds: Int
    var hasData: Bool

    /// Productividad = tiempo productivo / (productivo + improductivo).
    var productivity: Double {
        let base = productive + unproductive
        return base == 0 ? 0 : Double(productive) / Double(base)
    }
    var offline: Int { max(0, elapsed - total) }
    var offlineShare: Double { elapsed == 0 ? 0 : Double(offline) / Double(elapsed) }
}

extension AppStore {
    // MARK: Lectura

    func usage(on date: Date) -> UsageDay? { data.usage[DayKey.of(date)] }

    func category(of app: AppUsage) -> AppCategory {
        data.appCategories[app.id] ?? app.suggested
    }

    /// Apps del día ordenadas de más a menos uso.
    func apps(on date: Date) -> [AppUsage] {
        (usage(on: date)?.apps ?? []).sorted { $0.seconds > $1.seconds }
    }

    func detoxSessions(on date: Date) -> [DetoxSession] {
        data.detoxSessions.filter { $0.start.isSameDay(date) }.sorted { $0.start > $1.start }
    }

    var activeDetox: DetoxSession? { data.detoxSessions.first { $0.end == nil } }

    func detoxSummary(on date: Date) -> DetoxSummary {
        let day = usage(on: date)
        var p = 0, n = 0, u = 0
        for app in day?.apps ?? [] {
            switch category(of: app) {
            case .productive: p += app.seconds
            case .neutral: n += app.seconds
            case .unproductive: u += app.seconds
            }
        }
        let elapsed = date.isSameDay(Date())
            ? Int(Date().timeIntervalSince(date.startOfDay))
            : 86_400
        let detox = detoxSessions(on: date).reduce(0) { $0 + Int($1.duration) }
        return DetoxSummary(total: p + n + u, productive: p, neutral: n, unproductive: u,
                            pickups: day?.pickups ?? 0, firstPickup: day?.firstPickup,
                            elapsed: elapsed, detoxSeconds: detox, hasData: day != nil)
    }

    /// Uso por horas recalculado con las categorías actuales del usuario.
    func hourly(on date: Date) -> [HourUsage] {
        guard let day = usage(on: date) else { return Array(repeating: HourUsage(), count: 24) }
        // Si el usuario recategorizó apps, repartimos cada hora según la mezcla del día.
        let s = detoxSummary(on: date)
        let original = day.hourly
        let ratioP = Double(s.productive) / Double(max(1, s.total))
        let ratioU = Double(s.unproductive) / Double(max(1, s.total))
        return original.map { h in
            let t = Double(h.total)
            let pr = Int(t * ratioP), un = Int(t * ratioU)
            return HourUsage(productive: pr, neutral: max(0, h.total - pr - un), unproductive: un)
        }
    }

    /// Media diaria de los últimos 7 días con datos (para comparar).
    func weeklyAverageUsage(before date: Date) -> Int? {
        let days = (1...7).compactMap { usage(on: date.adding(days: -$0))?.totalSeconds }
        guard !days.isEmpty else { return nil }
        return days.reduce(0, +) / days.count
    }

    // MARK: Escritura

    func setCategory(_ category: AppCategory, for app: AppUsage) {
        data.appCategories[app.id] = category
    }

    func startDetox(minutes: Int) {
        guard activeDetox == nil else { return }
        let session = DetoxSession(start: Date(), goalMinutes: minutes)
        data.detoxSessions.append(session)
        NotificationService.scheduleTimer(seconds: minutes * 60,
                                          title: "Desconexión completada",
                                          body: "Llevas \(minutes) min sin móvil. ¡Bien hecho!",
                                          id: NotificationService.detoxID)
        updateDetoxActivity()
    }

    func stopDetox() {
        guard let i = data.detoxSessions.firstIndex(where: { $0.end == nil }) else { return }
        data.detoxSessions[i].end = Date()
        let s = data.detoxSessions[i]
        NotificationService.cancelTimer(id: NotificationService.detoxID)
        updateDetoxActivity()
        show(s.reachedGoal
             ? "Objetivo cumplido · \(Int(s.duration).usageLong) sin móvil"
             : "Desconexión guardada · \(Int(s.duration).usageLong)",
             icon: "leaf.fill")
    }
}
