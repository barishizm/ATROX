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

    /// The completion-handler form on purpose: the `async` one reports back from a background thread, and UIKit ends the
    /// app for that ("Call must be made on main thread").
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping @Sendable () -> Void
    ) {
        handleTap(on: response.notification.request.identifier, completion: completionHandler)
    }

    /// Opens what the notification is about, then reports back on the main thread, also when it leads nowhere.
    nonisolated func handleTap(on identifier: String, completion: @escaping @Sendable () -> Void) {
        let link = Self.link(for: identifier)
        Task { @MainActor in
            if let link { open(link) }
            completion()
        }
    }
}
