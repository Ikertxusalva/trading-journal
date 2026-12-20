import Foundation
import UIKit
import UserNotifications

/// Notificaciones locales para eventos, recordatorios, hábitos, rutinas y descansos entre series.
enum NotificationService {
    static func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Pide permiso solo cuando hace falta (al crear el primer aviso), no al abrir la app.
    static func requestAuthorizationIfNeeded() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            if settings.authorizationStatus == .notDetermined { requestAuthorization() }
        }
    }

    static func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            DispatchQueue.main.async { UIApplication.shared.open(url) }
        }
    }

    static func cancel(id: UUID) {
        cancel(prefix: id.uuidString)
    }

    static func cancel(prefix: String) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            let ids = requests.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    private static func add(id: String, title: String, body: String, trigger: UNNotificationTrigger) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    static func schedule(event: CalendarEvent) {
        cancel(id: event.id)
        guard let minutes = event.alertMinutes, !event.allDay else { return }
        requestAuthorizationIfNeeded()
        let fire = event.start.addingTimeInterval(TimeInterval(-minutes * 60))
        guard fire > Date() else { return }
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        let body = minutes == 0 ? "Empieza ahora" : "Empieza en \(minutes) min · \(event.start.timeString)"
        add(id: event.id.uuidString, title: event.title, body: body,
            trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
    }

    static func schedule(reminder: ReminderItem) {
        cancel(id: reminder.id)
        guard reminder.hasAlarm, !reminder.isDone, let due = reminder.dueDate, due > Date() else { return }
        requestAuthorizationIfNeeded()
        let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: due)
        add(id: reminder.id.uuidString, title: "Recordatorio", body: reminder.title,
            trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
    }

    static func schedule(habit: Habit) {
        cancel(id: habit.id)
        guard let time = habit.reminderTime else { return }
        requestAuthorizationIfNeeded()
        let hm = Calendar.current.dateComponents([.hour, .minute], from: time)
        for weekday in habit.weekdays {
            var comps = hm
            comps.weekday = weekday
            add(id: "\(habit.id.uuidString)-\(weekday)", title: habit.name, body: "¿Ya lo has hecho hoy? Mantén la racha.",
                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: true))
        }
    }

    static func schedule(routine: DailyRoutine) {
        cancel(id: routine.id)
        guard routine.isActive, routine.notify else { return }
        requestAuthorizationIfNeeded()
        let hm = Calendar.current.dateComponents([.hour, .minute], from: routine.time)
        for weekday in routine.weekdays {
            var comps = hm
            comps.weekday = weekday
            add(id: "\(routine.id.uuidString)-\(weekday)", title: routine.name,
                body: "\(routine.steps.count) pasos · empieza ahora",
                trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: true))
        }
    }

    static let restID = "ritmo-rest-timer"

    static func scheduleRest(seconds: Int, exerciseName: String) {
        scheduleTimer(seconds: seconds, title: "Descanso terminado", body: "Siguiente serie de \(exerciseName)")
    }

    static func scheduleTimer(seconds: Int, title: String, body: String) {
        cancelRest()
        guard seconds > 0 else { return }
        add(id: restID, title: title, body: body,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(seconds), repeats: false))
    }

    static func cancelRest() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [restID])
    }
}

/// Muestra las notificaciones también con la app abierta.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }
}
