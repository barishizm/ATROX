import DataKit
import Foundation
import UserNotifications

/// `NotificationService` on top of `UNUserNotificationCenter`.
struct UserNotificationService: NotificationService {
    func authorizationStatus() async -> NotificationAuthorization {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .notDetermined
        case .denied: .denied
        case .authorized, .provisional, .ephemeral: .authorized
        @unknown default: .denied
        }
    }

    func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func schedule(_ notification: LocalNotification) async throws {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.sound = .default
        let trigger: UNNotificationTrigger = if notification.followsClock {
            // No time zone in the parts: 17:00 stays 17:00 after a flight.
            UNCalendarNotificationTrigger(
                dateMatching: Calendar(identifier: .gregorian).dateComponents([.year, .month, .day, .hour, .minute], from: notification.fireDate),
                repeats: false
            )
        } else {
            UNTimeIntervalNotificationTrigger(timeInterval: max(1, notification.fireDate.timeIntervalSinceNow), repeats: false)
        }
        let request = UNNotificationRequest(identifier: notification.id, content: content, trigger: trigger)
        try await UNUserNotificationCenter.current().add(request)
    }

    func cancel(id: String) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }
}
