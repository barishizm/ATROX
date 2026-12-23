import DataKit
import Foundation

/// The free trial of a plan as dates: what the paywall draws and what the reminder is timed by.
struct TrialPlan: Equatable, Sendable {
    let days: Int
    let startsAt: Date
    let price: String
    let period: PurchaseProduct.Period

    /// nil when the plan has no trial, or this Apple Account has used it.
    init?(product: PurchaseProduct?, now: Date) {
        guard let product, product.isTrialEligible, let days = product.trialDays, days > 0 else { return nil }
        self.days = days
        self.startsAt = now
        self.price = product.displayPrice
        self.period = product.period
    }

    /// Two days before the end, so there is time to cancel (Apple needs one). Trials under four days get no reminder:
    /// it would arrive while the trial has hardly begun.
    var reminderDay: Int? { days >= 4 ? days - 2 : nil }

    func date(ofDay day: Int, calendar: Calendar = .current) -> Date { calendar.date(byAdding: .day, value: day, to: startsAt) ?? startsAt }
}

/// "Your trial ends in two days": a notification on this iPhone, promised on the paywall.
enum TrialReminder {
    static let identifier = "trial-ending"

    static func schedule(_ plan: TrialPlan, service: any NotificationService = UserNotificationService(), locale: Locale) async {
        guard let day = plan.reminderDay, await service.requestAuthorization() else { return }
        try? await service.schedule(LocalNotification(
            id: identifier, title: LocalizedText.text("trial.reminder.title", locale: locale),
            body: LocalizedText.text("trial.reminder.body", locale: locale), fireDate: plan.date(ofDay: day)
        ))
    }

    static func cancel(service: any NotificationService = UserNotificationService()) async { await service.cancel(id: identifier) }
}
