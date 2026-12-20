import SwiftUI
import UserNotifications

@main
struct RitmoApp: App {
    @StateObject private var store = AppStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(.white)
                .onAppear {
                    NotificationService.requestAuthorization()
                    store.rollOverReminders()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { store.saveNow() }
            if phase == .active { store.rollOverReminders() }
        }
    }
}
