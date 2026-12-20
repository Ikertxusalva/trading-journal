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
        let store = AppStore(storage: .memory)
        store.loadDemo()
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
        snap("6-entreno-en-curso", ActiveWorkoutView(), store: store, height: 900)
        store.discardWorkout()
        snap("7-captura", SmartCaptureSheet(), store: store)
        snap("8-retos", ChallengeSheet(length: .d21), store: store, height: 1300)
        store.data.onboarded = false
        snap("9-bienvenida", OnboardingView(), store: store)
        snap("10-detox", DetoxView(), store: store, height: 2300)
        snap("11-salud", HealthScreen(), store: store, height: 1900)
        snap("12-informe", WeekReportView(), store: store, height: 1300)
        snap("13-diagnostico", NavigationStack { DiagnosticsView() }, store: store, height: 2400)
    }
}
