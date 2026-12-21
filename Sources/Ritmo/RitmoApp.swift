import SwiftUI
import UserNotifications
import UIKit
#if canImport(EventKit)
import EventKit
#endif

@main
struct RitmoApp: App {
    @StateObject private var store: AppStore
    @Environment(\.scenePhase) private var scenePhase

    /// `-uitest` lo pasan las pruebas de interfaz: datos de ejemplo en memoria,
    /// sin animaciones y sin tocar los datos guardados.
    static let isUITesting = ProcessInfo.processInfo.arguments.contains("-uitest")

    init() {
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
        if Self.isUITesting {
            NotificationService.isMuted = true
            UIView.setAnimationsEnabled(false)
            _store = StateObject(wrappedValue: AppStore.forUITests())
        } else {
            _store = StateObject(wrappedValue: AppStore.live)
        }
    }

    var body: some Scene {
        WindowGroup {
            LaunchFlowView()
                .environmentObject(store)
                .preferredColorScheme(store.data.appearance.colorScheme)
                .tint(Theme.inverse)
                .onAppear { store.rollOverReminders() }
                #if canImport(EventKit)
                // Cambios en el Calendario o Recordatorios del iPhone.
                .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in
                    store.scheduleDeviceSync(after: 1.5)
                }
                #endif
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                store.saveNow()
                store.backUpNow()
                store.scheduleWeeklyReviewReminder()
                store.scheduleBedtimeReminder()
            }
            if phase == .active {
                store.applyWidgetActions()
                store.rollOverReminders()
                store.publishWidgets()
                // Siri aprende los nombres de tus hábitos y rutinas.
                AppStore.updateShortcutParameters()
                Task { await store.syncNow() }
                store.scheduleDeviceSync(after: 0.5)
            }
        }
    }
}
