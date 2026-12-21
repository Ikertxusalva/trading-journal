import Foundation
import UIKit
import UserNotifications

/// Notificaciones locales para eventos, recordatorios, hábitos, rutinas y descansos entre series.
enum NotificationService {
    /// En silencio no se programa ni se cancela nada (lo usa el diagnóstico para
    /// probar la lógica sin tocar los avisos reales del usuario).
    static var isMuted = false

    /// El centro de notificaciones solo existe dentro de una app (no en los tests sin app).
    static var isAvailable: Bool { Bundle.main.bundleURL.pathExtension == "app" }

    static func requestAuthorization() {
        guard !isMuted, isAvailable else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Pide permiso solo cuando hace falta (al crear el primer aviso), no al abrir la app.
    static func requestAuthorizationIfNeeded() {
        guard !isMuted, isAvailable else { return }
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
        guard !isMuted, isAvailable else { return }
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { requests in
            let ids = requests.map(\.identifier).filter { $0.hasPrefix(prefix) }
            center.removePendingNotificationRequests(withIdentifiers: ids)
        }
    }

    private static func add(id: String, title: String, body: String, trigger: UNNotificationTrigger) {
        guard !isMuted, isAvailable else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    static func schedule(event: CalendarEvent) {
        cancel(id: event.id)
        guard event.externalKey == nil, let minutes = event.alertMinutes, !event.allDay else { return }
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
        guard reminder.externalKey == nil, reminder.hasAlarm, !reminder.isDone, let due = reminder.dueDate, due > Date() else { return }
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

    /// Cada temporizador tiene su propio aviso: empezar una desconexión no
    /// debe borrar el aviso del descanso entre series (ni al revés).
    static let restID = "ritmo-rest-timer"
    static let focusID = "ritmo-focus-timer"
    static let detoxID = "ritmo-detox-timer"
    static let testID = "ritmo-test"
    static let weeklyReviewID = "ritmo-weekly-review"
    static let bedtimeID = "ritmo-bedtime"

    /// Aviso diario para irte a dormir (nil lo quita).
    static func scheduleBedtime(at time: (hour: Int, minute: Int)?) {
        cancelTimer(id: bedtimeID)
        guard let time else { return }
        var comps = DateComponents()
        comps.hour = time.hour
        comps.minute = time.minute
        add(id: bedtimeID, title: "Hora de ir preparándote",
            body: "En 30 minutos sueles acostarte. Deja el móvil y baja la luz para dormir mejor.",
            trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: true))
    }

    /// Aviso de la revisión semanal (uno solo pendiente; nil lo quita).
    static func scheduleWeeklyReview(at date: Date?) {
        cancelTimer(id: weeklyReviewID)
        guard let date, date > Date() else { return }
        let comps = Calendar.app.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        add(id: weeklyReviewID, title: "Revisa tu semana",
            body: "Dos minutos para ver cómo te ha ido y fijar la intención de la próxima semana.",
            trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
    }

    static func scheduleRest(seconds: Int, exerciseName: String) {
        scheduleTimer(seconds: seconds, title: "Descanso terminado", body: "Siguiente serie de \(exerciseName)")
    }

    static func scheduleTimer(seconds: Int, title: String, body: String, id: String = restID) {
        cancelTimer(id: id)
        guard seconds > 0 else { return }
        add(id: id, title: title, body: body,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(seconds), repeats: false))
    }

    static func cancelRest() { cancelTimer(id: restID) }

    static func cancelTimer(id: String) {
        guard !isMuted, isAvailable else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }

    /// Aviso de prueba (Ajustes → Diagnóstico).
    static func sendTest(after seconds: Int = 5) {
        add(id: testID, title: "Life OS funciona", body: "Las notificaciones llegan correctamente.",
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(seconds), repeats: false))
    }

    /// Estado del permiso de notificaciones y avisos programados.
    static func status() async -> (UNAuthorizationStatus, Int) {
        guard isAvailable else { return (.notDetermined, 0) }
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let pending = await center.pendingNotificationRequests()
        return (settings.authorizationStatus, pending.count)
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
