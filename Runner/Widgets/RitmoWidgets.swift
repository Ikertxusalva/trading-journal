import SwiftUI
import WidgetKit

// Extensión de widgets de Ritmo. Las vistas y los datos compartidos viven en
// Sources/Ritmo/Widgets (se compilan aquí y en la app); este archivo solo define
// los widgets, sus tamaños y cuándo se actualizan.

@main
struct RitmoWidgetBundle: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        HabitsWidget()
        WorkoutWidget()
        SleepWidget()
        LifeOSLiveActivity()
    }
}

// MARK: - Línea de tiempo

struct RitmoEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
    /// true si aún no hay datos de la app (sin App Group o sin abrirla).
    let isSample: Bool
}

struct RitmoProvider: TimelineProvider {
    func placeholder(in context: Context) -> RitmoEntry {
        RitmoEntry(date: Date(), snapshot: .sample(), isSample: false)
    }

    func getSnapshot(in context: Context, completion: @escaping (RitmoEntry) -> Void) {
        let now = Date()
        if context.isPreview, WidgetShared.readSnapshot() == nil {
            completion(RitmoEntry(date: now, snapshot: .sample(now: now), isSample: false))
        } else {
            completion(entry(at: now))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<RitmoEntry>) -> Void) {
        let now = Date()
        let cal = Calendar.current
        var dates: [Date] = [now]
        // Una entrada justo después de cada cosa con hora (para que «Siguiente»
        // avance solo) y otra a medianoche (día nuevo: todo vuelve a cero).
        if let stored = WidgetShared.readSnapshot() {
            for item in stored.agenda {
                if let t = item.time, t > now, t < now.addingTimeInterval(86_400) {
                    dates.append(t.addingTimeInterval(1))
                }
            }
        }
        let midnight = cal.startOfDay(for: now.addingTimeInterval(86_400))
        dates.append(midnight)
        dates = Array(Set(dates)).sorted().prefix(30).map { $0 }
        let entries = dates.map { entry(at: $0) }
        // Sin cambios en la app, vuelve a mirar como mucho en una hora.
        let refresh = min(now.addingTimeInterval(3600), dates.dropFirst().first ?? now.addingTimeInterval(3600))
        completion(Timeline(entries: entries, policy: .after(max(refresh, now.addingTimeInterval(300)))))
    }

    private func entry(at date: Date) -> RitmoEntry {
        if let stored = WidgetShared.readSnapshot() {
            return RitmoEntry(date: date, snapshot: stored.adjusted(to: date), isSample: false)
        }
        return RitmoEntry(date: date, snapshot: .sample(now: date), isSample: true)
    }
}

// MARK: - Widgets

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetShared.kind.today, provider: RitmoProvider()) { entry in
            TodayEntryView(entry: entry)
        }
        .configurationDisplayName("Hoy")
        .description("Tu progreso del día y lo siguiente en la agenda.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct TodayEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: RitmoEntry

    var body: some View {
        TodayWidgetView(snapshot: entry.snapshot, now: entry.date, family: family, isSample: entry.isSample)
            .containerBackground(RW.background, for: .widget)
            .widgetURL(URL(string: "ritmo://home"))
    }
}

struct HabitsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetShared.kind.habits, provider: RitmoProvider()) { entry in
            HabitsEntryView(entry: entry)
        }
        .configurationDisplayName("Hábitos")
        .description("Marca tus hábitos de hoy sin abrir la app.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}

struct HabitsEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: RitmoEntry

    var body: some View {
        HabitsWidgetView(snapshot: entry.snapshot, family: family, isSample: entry.isSample)
            .containerBackground(RW.background, for: .widget)
            .widgetURL(URL(string: "ritmo://routines"))
    }
}

struct WorkoutWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetShared.kind.workout, provider: RitmoProvider()) { entry in
            WorkoutEntryView(entry: entry)
        }
        .configurationDisplayName("Entreno")
        .description("Tu preparación de hoy, el próximo entreno y la semana.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct WorkoutEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: RitmoEntry

    var body: some View {
        WorkoutWidgetView(snapshot: entry.snapshot, now: entry.date, family: family, isSample: entry.isSample)
            .containerBackground(RW.background, for: .widget)
            .widgetURL(URL(string: "ritmo://workout"))
    }
}

struct SleepWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetShared.kind.sleep, provider: RitmoProvider()) { entry in
            SleepEntryView(entry: entry)
        }
        .configurationDisplayName("Sueño")
        .description("Cómo dormiste anoche y tu preparación de hoy.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

struct SleepEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: RitmoEntry

    var body: some View {
        SleepWidgetView(snapshot: entry.snapshot, family: family, isSample: entry.isSample)
            .containerBackground(RW.background, for: .widget)
            .widgetURL(URL(string: "ritmo://health"))
    }
}
