import XCTest
import SwiftUI
import UIKit
@testable import Ritmo

/// Renderiza las pantallas principales en modo claro y oscuro y guarda PNG
/// en la carpeta indicada por SNAPSHOT_DIR (en CI: TEST_RUNNER_SNAPSHOT_DIR).
@MainActor
final class ScreenshotTests: XCTestCase {
    private var outDir: URL {
        let path = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] ?? NSTemporaryDirectory()
        let url = URL(fileURLWithPath: path)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func sampleStore() -> AppStore {
        let store = AppStore()
        var d = AppData()
        d.seeded = true
        d.onboarded = true
        d.userName = "Iker"
        let cal = Calendar.app
        let today = Date().startOfDay
        func at(_ h: Int, _ m: Int = 0, _ day: Date = today) -> Date {
            cal.date(bySettingHour: h, minute: m, second: 0, of: day)!
        }
        let now = Date()
        d.events = [
            CalendarEvent(title: "Reunión de equipo", start: now.addingTimeInterval(-3 * 3600), end: now.addingTimeInterval(-2 * 3600), colorIndex: 0),
            CalendarEvent(title: "Comida con Mia", start: now.addingTimeInterval(45 * 60), end: now.addingTimeInterval(105 * 60), colorIndex: 2),
            CalendarEvent(title: "Clase de yoga", start: now.addingTimeInterval(4 * 3600), end: now.addingTimeInterval(5 * 3600), colorIndex: 3),
            CalendarEvent(title: "Dentista", start: at(17, 30, today.adding(days: 1)), end: at(18, 30, today.adding(days: 1)), colorIndex: 4),
            CalendarEvent(title: "Cumpleaños de Sara", start: today.adding(days: 4), end: today.adding(days: 5), allDay: true, colorIndex: 1),
        ]
        d.reminders = [
            ReminderItem(title: "Regalo para Sara"),
            ReminderItem(title: "Probar la receta de pasta"),
            ReminderItem(title: "Llamar a mamá", bucket: .today, priority: true),
            ReminderItem(title: "Renovar el DNI", bucket: .scheduled, dueDate: at(10, 0, today.adding(days: 3)), hasAlarm: true),
            ReminderItem(title: "Comprar zapatillas", bucket: .tomorrow, dueDate: today.adding(days: 1)),
            ReminderItem(title: "Enviar factura", bucket: .today, isDone: true, completedAt: now),
        ]
        var water = Habit(name: "Beber agua", icon: "drop.fill", colorIndex: 0, kind: .count, target: 8)
        var read = Habit(name: "Leer 20 páginas", icon: "book.fill", colorIndex: 3)
        var med = Habit(name: "Meditar", icon: "leaf.fill", colorIndex: 1, kind: .minutes, target: 10)
        let walk = Habit(name: "Caminar", icon: "figure.walk", colorIndex: 5)
        for i in 1...40 where i % 5 != 0 {
            read.log[DayKey.of(today.adding(days: -i))] = 1
            water.log[DayKey.of(today.adding(days: -i))] = i % 3 == 0 ? 5 : 8
            if i % 2 == 0 { med.log[DayKey.of(today.adding(days: -i))] = 10 }
        }
        read.log[DayKey.of(today)] = 1
        water.log[DayKey.of(today)] = 5
        d.habits = [water, read, med, walk]
        d.days[DayKey.of(today)] = DayNote(intention: "Hacer menos, pero mejor.", water: 5, focusMinutes: 50)
        d.routines = [DailyRoutine(name: "Rutina de mañana", icon: "sunrise.fill", colorIndex: 2, time: at(7), steps: [
            RoutineStep(title: "Vaso de agua", minutes: 1), RoutineStep(title: "Estiramientos", minutes: 10),
            RoutineStep(title: "Planificar el día", minutes: 5)])]
        d.routines[0].log[DayKey.of(today)] = [d.routines[0].steps[0].id]
        d.challenges = [Challenge(length: .d21, title: "21 días sin azúcar", rules: ["Sin azúcar añadido"],
                                  startDate: today.adding(days: -8),
                                  completedDays: Set((0...8).map { DayKey.of(today.adding(days: -$0)) }))]
        store.data = d
        store.install(StarterPlans.all[1])
        // Historial de entrenos
        for w in 0..<8 {
            for (k, t) in store.data.templates.enumerated() where (w + k) % 2 == 0 || w < 2 {
                let start = today.adding(days: -7 * w - k * 2).addingTimeInterval(18 * 3600)
                let logs = t.exercises.map { p in
                    ExerciseLog(exerciseID: p.exerciseID, sets: (0..<p.sets).map { _ in
                        SetLog(reps: p.reps, weight: 40 + Double(8 - w) * 2.5, done: true) })
                }
                store.data.sessions.append(WorkoutSession(templateID: t.id, name: t.name, start: start,
                                                          end: start.addingTimeInterval(3300), exercises: logs))
            }
        }
        for i in 0..<30 { store.addWeight(78.4 - Double(i) * 0.06 + (i % 3 == 0 ? 0.3 : 0), date: today.adding(days: -29 + i)) }
        return store
    }

    private func snap<V: View>(_ name: String, _ view: V, store: AppStore, height: CGFloat = 852) {
        for scheme in [UIUserInterfaceStyle.dark, .light] {
            let root = view
                .environmentObject(store)
                .tint(Theme.inverse)
                .preferredColorScheme(scheme == .dark ? .dark : .light)
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: height))
            window.overrideUserInterfaceStyle = scheme
            let host = UIHostingController(rootView: root)
            window.rootViewController = host
            window.makeKeyAndVisible()
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(1.2))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            var image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { ctx in
                (scheme == .dark ? UIColor.black : UIColor(white: 0.95, alpha: 1)).setFill()
                ctx.fill(window.bounds)
                host.view.layer.render(in: ctx.cgContext)
            }
            if isBlank(image) {
                let renderer = ImageRenderer(content: root.frame(width: 393, height: height))
                renderer.scale = 2
                if let alt = renderer.uiImage { image = alt }
                print("SNAPSHOT \(name): layer.render vacío, usando ImageRenderer")
            }
            let file = outDir.appendingPathComponent("\(name)-\(scheme == .dark ? "oscuro" : "claro").png")
            try? image.pngData()?.write(to: file)
            window.isHidden = true
        }
    }

    /// ¿La imagen es de un solo color? (muestreo de píxeles)
    private func isBlank(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage, let data = cg.dataProvider?.data, let ptr = CFDataGetBytePtr(data) else { return true }
        let len = CFDataGetLength(data)
        let first = (ptr[0], ptr[1], ptr[2])
        var i = 0
        while i < len - 4 {
            if (ptr[i], ptr[i + 1], ptr[i + 2]) != first { return false }
            i += 4 * 997
        }
        return true
    }

    func testScreens() throws {
        let store = sampleStore()
        snap("1-inicio", RootView(), store: store, height: 1700)
        snap("2-agenda", CalendarScreen(), store: store, height: 1300)
        snap("3-recordatorios", NavigationStack { RemindersScreen() }, store: store, height: 1300)
        snap("4-entreno", WorkoutHomeView(), store: store, height: 2100)
        snap("5-rutina", HabitsScreen(), store: store, height: 1900)
        store.startWorkout(from: store.data.templates.first)
        store.activeSession?.exercises[0].sets[0].done = true
        snap("6-entreno-en-curso", ActiveWorkoutView(), store: store, height: 1200)
        store.discardWorkout()
        snap("7-captura", SmartCaptureSheet(), store: store)
        snap("8-retos", ChallengeSheet(length: .d21), store: store, height: 1300)
        store.data.onboarded = false
        snap("9-bienvenida", OnboardingView(), store: store)
    }
}
