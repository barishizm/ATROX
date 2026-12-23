import DataKit
import Foundation
import UserNotifications

/// Receives notification taps and opens what they were about. The handler is attached once the container exists, so a
/// tap that cold-starts the app is remembered until then.
@MainActor
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()

    private var pending: DeepLink?
    var onOpen: (@MainActor (DeepLink) -> Void)? {
        didSet {
            guard let link = pending, let onOpen else { return }
            pending = nil
            onOpen(link)
        }
    }

    func open(_ link: DeepLink) {
        if let onOpen { onOpen(link) } else { pending = link }
    }

    /// Where a notification leads; nil for one that only informs.
    nonisolated static func link(for identifier: String) -> DeepLink? {
        switch identifier {
        case WeeklySummaryNotification.identifier: .weeklySummary
        case RestTimerController.notificationId: .resumeWorkout
        case let id where TrainingReminder.isReminder(id): .tab(.workout)
        default: nil
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard let link = Self.link(for: response.notification.request.identifier) else { return }
        await MainActor.run { NotificationRouter.shared.open(link) }
    }
}
