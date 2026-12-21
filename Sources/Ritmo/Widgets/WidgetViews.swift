#if os(iOS)
import SwiftUI
import UIKit
import WidgetKit
import AppIntents

// MARK: - Estilo de los widgets
//
// Mismo lenguaje que la app ("Life OS 3"): base monocroma, un verde de marca y
// color solo donde significa algo. Se compila también en la extensión, así que
// no usa `Theme` (vive en la app) sino estos tokens equivalentes.

enum RW {
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }

    static let background = dynamic(0xFFFFFF, 0x0E100F)
    static let text = dynamic(0x0B0B0B, 0xF2F2F2)
    static let secondary = dynamic(0x6B6B6B, 0x9E9E9E)
    static let tertiary = dynamic(0xA3A3A3, 0x5E5E5E)
    static let track = dynamic(0xE9E9E9, 0x262826)
    static let fill = dynamic(0xF2F2F2, 0x1A1D1B)
    static let brand = dynamic(0x00A35C, 0x00D98F)
    static let readinessHigh = dynamic(0x00A35C, 0x00D98F)
    static let readinessMid = dynamic(0xB07D00, 0xEFB300)
    static let readinessLow = dynamic(0xD41A4A, 0xF0466F)

    static let palette: [Color] = [
        dynamic(0x0077C6, 0x3FA3F0), // agenda
        dynamic(0x008F76, 0x2FD3A8), // entreno
        dynamic(0xC2661F, 0xEE8545), // recordatorios
        dynamic(0x7A55C4, 0xA88AE0), // hábitos
        dynamic(0xDE1C4E, 0xF0466F),
        dynamic(0xB07D00, 0xEFB300),
    ]

    static func color(_ index: Int) -> Color {
        palette[((index % palette.count) + palette.count) % palette.count]
    }

    static func readinessColor(_ value: Int) -> Color {
        value >= 70 ? readinessHigh : value >= 45 ? readinessMid : readinessLow
    }

    static let mono = Font.system(size: 11, weight: .medium, design: .monospaced)

    private static let es = Locale(identifier: "es_ES")

    static func time(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = es
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    static func shortDay(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = es
        f.dateFormat = "EEE d"
        return f.string(from: date).replacingOccurrences(of: ".", with: "").uppercased()
    }

    static func longDay(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = es
        f.dateFormat = "EEEE d 'de' MMMM"
        let s = f.string(from: date)
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    /// «Hoy 18:30», «Mañana 07:30» o «Jue 18:30».
    static func when(_ date: Date, from now: Date) -> String {
        let cal = Calendar.current
        if cal.isDate(date, inSameDayAs: now) { return "Hoy \(time(date))" }
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: now), cal.isDate(date, inSameDayAs: tomorrow) {
            return "Mañana \(time(date))"
        }
        let f = DateFormatter()
        f.locale = es
        f.dateFormat = "EEE"
        let day = f.string(from: date).replacingOccurrences(of: ".", with: "")
        return day.prefix(1).uppercased() + day.dropFirst()
    }

    static func pending(_ n: Int) -> String { n == 1 ? "pendiente" : "pendientes" }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

// MARK: - Piezas

struct RWRing: View {
    var progress: Double
    var lineWidth: CGFloat = 7
    var color: Color = RW.brand

    var body: some View {
        ZStack {
            Circle().stroke(RW.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(progress, 1)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
        }
        .padding(lineWidth / 2)
    }
}

/// Cabecera de cada widget: etiqueta en mono y, a la derecha, un dato corto.
struct RWHeader: View {
    var title: String
    var trailing: String = ""
    var isSample = false

    var body: some View {
        HStack(spacing: 4) {
            Text(isSample ? "ABRE LIFE OS" : title)
                .font(RW.mono)
                .foregroundStyle(isSample ? RW.brand : RW.secondary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(trailing)
                .font(RW.mono)
                .foregroundStyle(RW.secondary)
                .lineLimit(1)
        }
    }
}

struct RWAgendaRow: View {
    var item: WidgetSnapshot.Item
    var now: Date

    var body: some View {
        HStack(spacing: 8) {
            Text(item.time.map(RW.time) ?? "—")
                .font(.system(size: 12, weight: .medium, design: .monospaced))
                .foregroundStyle(RW.secondary)
                .frame(width: 40, alignment: .leading)
            RoundedRectangle(cornerRadius: 1.5)
                .fill(RW.color(item.colorIndex))
                .frame(width: 3, height: 16)
            Text(item.title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(RW.text)
                .lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: item.symbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(RW.tertiary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Botón redondo de un hábito: lleno y con ✓ si está hecho.
struct RWHabitButton: View {
    var habit: WidgetSnapshot.HabitItem
    var dayKey: String
    var size: CGFloat = 40
    var interactive = true

    var body: some View {
        if interactive {
            Button(intent: ToggleHabitIntent(habitID: habit.id, dayKey: dayKey)) { face }
                .buttonStyle(.plain)
                .accessibilityLabel(habit.isDone ? "\(habit.name), hecho" : "\(habit.name), sin hacer")
        } else {
            face
        }
    }

    private var face: some View {
        let color = RW.color(habit.colorIndex)
        return ZStack {
            Circle().fill(habit.isDone ? color : RW.fill)
            if !habit.isDone && habit.target > 1 {
                Circle()
                    .trim(from: 0, to: Double(habit.value) / Double(habit.target))
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(1.5)
            }
            Image(systemName: habit.isDone ? "checkmark" : habit.icon)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(habit.isDone ? Color.white : color)
        }
        .frame(width: size, height: size)
        .widgetAccentable()
    }
}

// MARK: - Widget «Hoy»

struct TodayWidgetView: View {
    var snapshot: WidgetSnapshot
    var now: Date
    var family: WidgetFamily
    var isSample = false

    var body: some View {
        switch family {
        case .systemSmall: small
        case .systemMedium: medium
        case .systemLarge, .systemExtraLarge: large
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline: inline
        @unknown default: small
        }
    }

    private var next: WidgetSnapshot.Item? { snapshot.next(after: now) }

    private var ringWithPercent: some View {
        RWRing(progress: snapshot.progress, lineWidth: 7)
            .overlay {
                Text("\(Int((snapshot.progress * 100).rounded()))%")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(RW.text)
                    .monospacedDigit()
            }
    }

    private var remainingBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(snapshot.remaining == 0 ? "✓" : "\(snapshot.remaining)")
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .foregroundStyle(snapshot.remaining == 0 ? RW.brand : RW.text)
                .contentTransition(.numericText())
                .monospacedDigit()
            Text(snapshot.remaining == 0 ? "todo hecho" : RW.pending(snapshot.remaining))
                .font(.system(size: 12))
                .foregroundStyle(RW.secondary)
        }
    }

    @ViewBuilder
    private func nextBlock(_ item: WidgetSnapshot.Item?) -> some View {
        if let item {
            HStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(RW.color(item.colorIndex))
                    .frame(width: 3, height: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.time.map { RW.when($0, from: now) } ?? "")
                        .font(RW.mono)
                        .foregroundStyle(RW.secondary)
                    Text(item.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(RW.text)
                        .lineLimit(1)
                }
            }
        } else {
            Text("Nada más con hora hoy")
                .font(.system(size: 12))
                .foregroundStyle(RW.secondary)
                .frame(height: 30, alignment: .leading)
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            RWHeader(title: RW.shortDay(now), isSample: isSample)
            Spacer(minLength: 6)
            HStack(spacing: 12) {
                ringWithPercent.frame(width: 54, height: 54)
                remainingBlock
            }
            Spacer(minLength: 6)
            nextBlock(next)
        }
    }

    private var medium: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                RWHeader(title: RW.shortDay(now), isSample: isSample)
                Spacer(minLength: 6)
                ringWithPercent.frame(width: 58, height: 58)
                Spacer(minLength: 6)
                Text("\(snapshot.remaining) \(RW.pending(snapshot.remaining))")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(RW.secondary)
                    .lineLimit(1)
            }
            .frame(width: 104, alignment: .leading)

            VStack(alignment: .leading, spacing: 8) {
                RWHeader(title: "SIGUIENTE", trailing: "\(snapshot.habitsDone)/\(snapshot.habitsTotal) hábitos")
                let items = snapshot.upcoming(after: now, limit: 3)
                if items.isEmpty {
                    Spacer()
                    Label("Nada más por hoy", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(RW.brand)
                    Spacer()
                } else {
                    ForEach(items) { RWAgendaRow(item: $0, now: now) }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 12) {
            RWHeader(title: "LIFE OS", isSample: isSample)
            HStack(spacing: 14) {
                RWRing(progress: snapshot.progress, lineWidth: 9)
                    .frame(width: 74, height: 74)
                    .overlay {
                        Text("\(Int((snapshot.progress * 100).rounded()))%")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                VStack(alignment: .leading, spacing: 4) {
                    Text(RW.longDay(now))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(RW.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Text(snapshot.remaining == 0 ? "Todo hecho por hoy" : "Te quedan \(snapshot.remaining) cosas")
                        .font(.system(size: 13))
                        .foregroundStyle(RW.secondary)
                    HStack(spacing: 12) {
                        stat("Hábitos", "\(snapshot.habitsDone)/\(snapshot.habitsTotal)")
                        stat("Tareas", "\(snapshot.tasksDone)/\(snapshot.tasksTotal)")
                        stat("Agua", "\(snapshot.water)/\(snapshot.waterGoal)")
                    }
                    .padding(.top, 2)
                }
            }
            Rectangle().fill(RW.track).frame(height: 1)
            VStack(alignment: .leading, spacing: 9) {
                let items = snapshot.upcoming(after: now, limit: 4)
                if items.isEmpty {
                    Label("Nada más en la agenda de hoy", systemImage: "checkmark.circle.fill")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(RW.brand)
                } else {
                    ForEach(items) { RWAgendaRow(item: $0, now: now) }
                }
            }
            Spacer(minLength: 0)
            if !snapshot.habits.isEmpty {
                Rectangle().fill(RW.track).frame(height: 1)
                HStack(spacing: 0) {
                    ForEach(snapshot.habits.prefix(5)) { habit in
                        VStack(spacing: 4) {
                            RWHabitButton(habit: habit, dayKey: snapshot.dayKey, size: 38, interactive: !isSample)
                            Text(habit.name)
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(RW.secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(RW.text)
                .monospacedDigit()
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(RW.secondary)
        }
    }

    private var circular: some View {
        Gauge(value: snapshot.progress) {
            Image(systemName: "circle.circle")
        } currentValueLabel: {
            Text(snapshot.remaining == 0 ? "✓" : "\(snapshot.remaining)")
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let next {
                Text(next.time.map { RW.when($0, from: now) } ?? "Siguiente")
                    .font(.system(size: 12, weight: .semibold))
                    .widgetAccentable()
                Text(next.title)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
            } else {
                Text("Hoy").font(.system(size: 12, weight: .semibold)).widgetAccentable()
                Text("Nada más con hora").font(.system(size: 14, weight: .semibold))
            }
            Text("\(snapshot.remaining) \(RW.pending(snapshot.remaining)) · \(Int((snapshot.progress * 100).rounded()))%")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var inline: some View {
        if let next, let t = next.time {
            Text("\(RW.time(t)) \(next.title)")
        } else {
            Text("\(snapshot.remaining) \(RW.pending(snapshot.remaining)) hoy")
        }
    }
}

// MARK: - Widget «Hábitos»

struct HabitsWidgetView: View {
    var snapshot: WidgetSnapshot
    var family: WidgetFamily
    var isSample = false

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .systemMedium: medium
        default: small
        }
    }

    private var header: some View {
        RWHeader(title: "HÁBITOS", trailing: "\(snapshot.habitsDone)/\(snapshot.habitsTotal)", isSample: isSample)
    }

    @ViewBuilder
    private var empty: some View {
        VStack(spacing: 6) {
            Image(systemName: "plus.circle")
                .font(.system(size: 22))
                .foregroundStyle(RW.tertiary)
            Text("Crea hábitos en Life OS")
                .font(.system(size: 12))
                .foregroundStyle(RW.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if snapshot.habits.isEmpty {
                empty
            } else {
                let items = Array(snapshot.habits.prefix(4))
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow { cell(items, 0); cell(items, 1) }
                    GridRow { cell(items, 2); cell(items, 3) }
                }
            }
        }
    }

    @ViewBuilder
    private func cell(_ items: [WidgetSnapshot.HabitItem], _ i: Int) -> some View {
        if i < items.count {
            VStack(spacing: 3) {
                RWHabitButton(habit: items[i], dayKey: snapshot.dayKey, size: 34, interactive: !isSample)
                Text(items[i].name)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(RW.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
        } else {
            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
        }
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if snapshot.habits.isEmpty {
                empty
            } else {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(snapshot.habits.prefix(5)) { habit in
                        VStack(spacing: 5) {
                            RWHabitButton(habit: habit, dayKey: snapshot.dayKey, size: 44, interactive: !isSample)
                            Text(habit.name)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(RW.text)
                                .lineLimit(1)
                            Text(habit.target > 1 ? "\(habit.value)/\(habit.target)" : habit.streak > 0 ? "\(habit.streak) d" : "—")
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(habit.streak > 0 || habit.target > 1 ? RW.secondary : RW.tertiary)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var circular: some View {
        Gauge(value: Double(snapshot.habitsDone), in: 0...Double(max(snapshot.habitsTotal, 1))) {
            Image(systemName: "checkmark")
        } currentValueLabel: {
            Text("\(snapshot.habitsDone)/\(snapshot.habitsTotal)")
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
    }
}

// MARK: - Widget «Entreno»

struct WorkoutWidgetView: View {
    var snapshot: WidgetSnapshot
    var now: Date
    var family: WidgetFamily
    var isSample = false

    private var w: WidgetSnapshot.Workout { snapshot.workout }

    var body: some View {
        switch family {
        case .accessoryRectangular: rectangular
        case .systemMedium: medium
        default: small
        }
    }

    private var nextLine: String {
        if w.doneToday { return "Hecho hoy" }
        guard let date = w.nextDate else { return "Sin plan" }
        return RW.when(date, from: now)
    }

    private var weekDots: some View {
        HStack(spacing: 4) {
            ForEach(0..<max(w.weekGoal, 1), id: \.self) { i in
                Capsule()
                    .fill(i < w.weekDone ? RW.color(1) : RW.track)
                    .frame(height: 6)
                    .widgetAccentable(i < w.weekDone)
            }
        }
    }

    @ViewBuilder
    private var readinessBlock: some View {
        if let r = w.readiness {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(r)")
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .foregroundStyle(RW.readinessColor(r))
                    .monospacedDigit()
                    .widgetAccentable()
                Text(w.readinessLabel ?? "Preparación")
                    .font(.system(size: 11))
                    .foregroundStyle(RW.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(w.weekDone)/\(w.weekGoal)")
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .foregroundStyle(RW.text)
                    .monospacedDigit()
                Text("entrenos esta semana")
                    .font(.system(size: 11))
                    .foregroundStyle(RW.secondary)
                    .lineLimit(1)
            }
        }
    }

    private var nextWorkout: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(nextLine.uppercased())
                .font(RW.mono)
                .foregroundStyle(w.doneToday ? RW.brand : RW.secondary)
            Text(w.nextName.map { "\(w.nextEmoji ?? "") \($0)".trimmingCharacters(in: .whitespaces) } ?? "Elige un plan en Life OS")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(RW.text)
                .lineLimit(1)
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            RWHeader(title: "ENTRENO", trailing: w.readiness == nil ? "" : "\(w.weekDone)/\(w.weekGoal)", isSample: isSample)
            Spacer(minLength: 4)
            readinessBlock
            Spacer(minLength: 4)
            nextWorkout
            weekDots.padding(.top, 8)
        }
    }

    private var medium: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                RWHeader(title: "ENTRENO", isSample: isSample)
                Spacer(minLength: 4)
                if let r = w.readiness {
                    RWRing(progress: Double(r) / 100, lineWidth: 8, color: RW.readinessColor(r))
                        .frame(width: 66, height: 66)
                        .overlay {
                            VStack(spacing: -2) {
                                Text("\(r)")
                                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                                    .monospacedDigit()
                                Text("prep.")
                                    .font(.system(size: 9))
                                    .foregroundStyle(RW.secondary)
                            }
                        }
                } else {
                    RWRing(progress: Double(w.weekDone) / Double(max(w.weekGoal, 1)), lineWidth: 8, color: RW.color(1))
                        .frame(width: 66, height: 66)
                        .overlay {
                            Text("\(w.weekDone)/\(w.weekGoal)")
                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                        }
                }
                Spacer(minLength: 4)
                Text(w.readinessLabel ?? "Sin datos de Salud")
                    .font(.system(size: 11))
                    .foregroundStyle(RW.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(width: 104, alignment: .leading)

            VStack(alignment: .leading, spacing: 0) {
                RWHeader(title: "PRÓXIMO", trailing: "")
                Spacer(minLength: 4)
                Text(w.nextName.map { "\(w.nextEmoji ?? "") \($0)".trimmingCharacters(in: .whitespaces) } ?? "Elige un plan en Life OS")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(RW.text)
                    .lineLimit(2)
                Text(nextLine)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(w.doneToday ? RW.brand : RW.secondary)
                Spacer(minLength: 6)
                HStack {
                    Text("Semana")
                        .font(.system(size: 11))
                        .foregroundStyle(RW.secondary)
                    Spacer()
                    Text("\(w.weekDone) de \(w.weekGoal)")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(RW.text)
                }
                weekDots.padding(.top, 4)
                Text(w.streakWeeks > 0 ? "\(w.streakWeeks) \(w.streakWeeks == 1 ? "semana" : "semanas") seguidas" : "Empieza tu racha")
                    .font(.system(size: 11))
                    .foregroundStyle(RW.secondary)
                    .padding(.top, 6)
            }
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(w.readiness.map { "Entreno · prep. \($0)" } ?? "Entreno")
                .font(.system(size: 12, weight: .semibold))
                .widgetAccentable()
            Text(w.nextName ?? "Sin plan")
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
            Text("\(nextLine) · \(w.weekDone)/\(w.weekGoal) semana")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Sueño

struct SleepWidgetView: View {
    var snapshot: WidgetSnapshot
    var family: WidgetFamily
    var isSample = false

    private var s: WidgetSnapshot.Sleep? { snapshot.sleep }

    static let deep = Color(red: 0.33, green: 0.27, blue: 0.78)
    static let core = RW.dynamic(0x9C7BD9, 0xB79CF0)
    static let rem = RW.dynamic(0x2E9BD6, 0x5BC0F2)
    static let awake = RW.dynamic(0xE08A1E, 0xF5A83C)
    static let tint = RW.dynamic(0x9C7BD9, 0xB79CF0)

    static func scoreColor(_ v: Int) -> Color {
        v >= 70 ? tint : (v >= 50 ? RW.readinessMid : RW.readinessLow)
    }

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .systemMedium: medium
        default: small
        }
    }

    private var timesText: String {
        guard let s, let b = s.bedtime, let w = s.wakeTime else { return "" }
        return "\(RW.time(b))–\(RW.time(w))"
    }

    private func scoreRing(_ size: CGFloat, line: CGFloat) -> some View {
        let score = s?.score ?? 0
        return RWRing(progress: Double(score) / 100, lineWidth: line, color: Self.scoreColor(score))
            .frame(width: size, height: size)
            .overlay {
                VStack(spacing: -2) {
                    Text(s?.score.map(String.init) ?? "—")
                        .font(.system(size: size * 0.3, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(RW.text)
                    Text("sueño")
                        .font(.system(size: 9))
                        .foregroundStyle(RW.secondary)
                }
            }
    }

    private var stageBar: some View {
        GeometryReader { geo in
            let parts: [(Int, Color)] = [(s?.deep ?? 0, Self.deep), (s?.core ?? 0, Self.core),
                                         (s?.rem ?? 0, Self.rem), (s?.awake ?? 0, Self.awake)]
            let total = max(1, parts.reduce(0) { $0 + $1.0 })
            HStack(spacing: 2) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                    if p.0 > 0 {
                        Capsule().fill(p.1)
                            .frame(width: max(3, (geo.size.width - 6) * CGFloat(p.0) / CGFloat(total)))
                    }
                }
            }
        }
        .frame(height: 6)
    }

    @ViewBuilder
    private var readinessLine: some View {
        if let r = s?.readiness {
            HStack(spacing: 4) {
                Circle().fill(RW.readinessColor(r)).frame(width: 6, height: 6)
                Text("Preparación \(r)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(RW.text)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 4) {
            RWHeader(title: "SUEÑO", isSample: isSample)
            Spacer(minLength: 2)
            Image(systemName: "moon.zzz.fill").font(.system(size: 26)).foregroundStyle(Self.tint)
            Text("Sin datos de sueño")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(RW.text)
            Text("Duerme con el reloj y conecta Salud en Life OS.")
                .font(.system(size: 11))
                .foregroundStyle(RW.secondary)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var small: some View {
        if let s {
            VStack(alignment: .leading, spacing: 0) {
                RWHeader(title: "SUEÑO", trailing: s.label?.uppercased() ?? "", isSample: isSample)
                Spacer(minLength: 4)
                HStack(alignment: .center, spacing: 10) {
                    scoreRing(58, line: 7)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.durationText)
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .foregroundStyle(RW.text)
                            .monospacedDigit()
                            .minimumScaleFactor(0.8)
                            .lineLimit(1)
                        Text(timesText)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(RW.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                Spacer(minLength: 6)
                if s.hasStages { stageBar.padding(.bottom, 6) }
                readinessLine
            }
        } else { empty }
    }

    @ViewBuilder
    private var medium: some View {
        if let s {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    RWHeader(title: "SUEÑO", isSample: isSample)
                    Spacer(minLength: 4)
                    scoreRing(72, line: 8)
                    Spacer(minLength: 4)
                    Text(s.label ?? "Anoche")
                        .font(.system(size: 11))
                        .foregroundStyle(RW.secondary)
                        .lineLimit(1)
                }
                .frame(width: 96, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) {
                    RWHeader(title: "ANOCHE", trailing: timesText)
                    Spacer(minLength: 4)
                    Text(s.durationText)
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                        .foregroundStyle(RW.text)
                        .monospacedDigit()
                    if s.hasStages {
                        stageBar.padding(.top, 6)
                        HStack(spacing: 8) {
                            legend("Prof.", s.deep, Self.deep)
                            legend("REM", s.rem, Self.rem)
                            legend("Desp.", s.awake, Self.awake)
                        }
                        .padding(.top, 5)
                    }
                    Spacer(minLength: 6)
                    readinessLine
                    if let l = s.readinessLabel {
                        Text(l)
                            .font(.system(size: 11))
                            .foregroundStyle(RW.secondary)
                            .lineLimit(1)
                    }
                }
            }
        } else { empty }
    }

    private func legend(_ name: String, _ minutes: Int?, _ color: Color) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text("\(name) \(minutes ?? 0)m")
                .font(.system(size: 10))
                .foregroundStyle(RW.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private var circular: some View {
        Gauge(value: Double(s?.score ?? 0), in: 0...100) {
            Image(systemName: "moon.fill")
        } currentValueLabel: {
            Text(s?.score.map(String.init) ?? "—").monospacedDigit()
        }
        .gaugeStyle(.accessoryCircular)
        .widgetAccentable()
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(s?.score.map { "Sueño · \($0)" } ?? "Sueño")
                .font(.system(size: 12, weight: .semibold))
                .widgetAccentable()
            Text(s?.durationText ?? "Sin datos")
                .font(.system(size: 14, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
            Text(s?.readiness.map { "Preparación \($0)" } ?? timesText)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
#endif
