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

    /// Conflicto de sincronización: tarjeta de Inicio y la pregunta con las dos versiones.
    func testSyncConflict() throws {
        let store = sampleStore()
        let fake = FakeSyncTransport()
        store.syncEnvironment = Diagnostics.syncStore(fake).syncEnvironment
        let ledger = try XCTUnwrap(store.syncEnvironment?.ledger)
        var other = store.data
        other.habits.removeLast()
        other.events.append(contentsOf: other.events.prefix(3))
        let cal = Calendar.app
        let remoteDate = cal.date(bySettingHour: 10, minute: 15, second: 0, of: Date())!
        let localSince = cal.date(bySettingHour: 9, minute: 2, second: 0, of: Date())!
        let payload = try XCTUnwrap(SyncService.payload(other))
        // La hoja vuelve a mirar tu cuenta al abrirse: la cuenta simulada sigue en esa versión.
        fake.remote = SyncService.Remote(payload: payload, stamp: "s1", updatedAt: remoteDate, device: "iPhone de Iker")
        ledger.user = Diagnostics.syncUser
        ledger.stamp = "s0"
        ledger.digest = "versión anterior"
        ledger.dirty = true
        ledger.conflictPayload = payload
        ledger.conflict = SyncConflict(remoteStamp: "s1", remoteDevice: "iPhone de Iker", remoteDate: remoteDate,
                                       localSince: localSince, since: remoteDate)
        store.restoreSyncPause()
        XCTAssertNotNil(store.syncConflictVersions(), "La pregunta debería tener las dos versiones")
        snap("14-conflicto-tarjeta", ScrollView { SyncConflictCard().padding() }, store: store, height: 500)
        snap("15-conflicto-pregunta", SyncConflictSheet(), store: store)
        store.syncState.paused = SyncPause(remoteFormat: 2, remoteApp: "3.4")
        store.syncState.conflict = nil
        snap("16-pausa-tarjeta", ScrollView { SyncPauseCard().padding() }, store: store, height: 500)
    }

    /// Galería con todos los widgets (inicio y pantalla de bloqueo) a su tamaño real.
    func testWidgets() throws {
        let store = sampleStore()
        let now = Calendar.app.date(bySettingHour: 9, minute: 5, second: 0, of: Date())!
        let snapshot = store.widgetSnapshot(now: now)
        XCTAssertFalse(snapshot.habits.isEmpty, "Los datos de ejemplo deberían tener hábitos para hoy")
        snap("14-widgets", WidgetGallery(snapshot: snapshot, now: now), store: store, height: 1640)
    }
}

/// Simula la pantalla de inicio con cada widget en su marco real (iPhone de 393 pt).
private struct WidgetGallery: View {
    let snapshot: WidgetSnapshot
    let now: Date
    @Environment(\.colorScheme) private var scheme

    private func tile<V: View>(_ width: CGFloat, _ height: CGFloat, @ViewBuilder _ content: () -> V) -> some View {
        content()
            .padding(16)
            .frame(width: width, height: height)
            .background(RW.background)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    }

    private func lock<V: View>(_ width: CGFloat, @ViewBuilder _ content: () -> V) -> some View {
        content()
            .foregroundStyle(.white)
            .padding(width > 80 ? 8 : 0)
            .frame(width: width, height: 72)
            .background(.white.opacity(0.16))
            .clipShape(RoundedRectangle(cornerRadius: width > 80 ? 14 : 36, style: .continuous))
            .environment(\.colorScheme, .dark)
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("Widgets de Life OS")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(scheme == .dark ? .white : .black)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 16) {
                tile(172, 172) { TodayWidgetView(snapshot: snapshot, now: now, family: .systemSmall) }
                tile(172, 172) { HabitsWidgetView(snapshot: snapshot, family: .systemSmall) }
            }
            HStack(spacing: 16) {
                tile(172, 172) { WorkoutWidgetView(snapshot: snapshot, now: now, family: .systemSmall) }
                tile(172, 172) { TodayWidgetView(snapshot: .sample(now: now), now: now, family: .systemSmall, isSample: true) }
            }
            tile(360, 172) { TodayWidgetView(snapshot: snapshot, now: now, family: .systemMedium) }
            tile(360, 172) { HabitsWidgetView(snapshot: snapshot, family: .systemMedium) }
            tile(360, 172) { WorkoutWidgetView(snapshot: snapshot, now: now, family: .systemMedium) }
            tile(360, 382) { TodayWidgetView(snapshot: snapshot, now: now, family: .systemLarge) }
            VStack(alignment: .leading, spacing: 10) {
                Text("Pantalla de bloqueo")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.8))
                HStack(spacing: 10) {
                    lock(72) { TodayWidgetView(snapshot: snapshot, now: now, family: .accessoryCircular) }
                    lock(72) { HabitsWidgetView(snapshot: snapshot, family: .accessoryCircular) }
                    lock(186) { TodayWidgetView(snapshot: snapshot, now: now, family: .accessoryRectangular) }
                }
                HStack(spacing: 10) {
                    lock(186) { WorkoutWidgetView(snapshot: snapshot, now: now, family: .accessoryRectangular) }
                    lock(160) { TodayWidgetView(snapshot: snapshot, now: now, family: .accessoryInline).font(.system(size: 14)) }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(red: 0.07, green: 0.11, blue: 0.09))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            LinearGradient(colors: scheme == .dark
                           ? [Color(red: 0.05, green: 0.08, blue: 0.07), Color(red: 0.02, green: 0.02, blue: 0.03)]
                           : [Color(red: 0.86, green: 0.92, blue: 0.89), Color(red: 0.93, green: 0.93, blue: 0.95)],
                           startPoint: .top, endPoint: .bottom)
        )
    }
}
