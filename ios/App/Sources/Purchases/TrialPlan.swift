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

/// How the running trial stands, as far as StoreKit can tell right now.
enum TrialState: Equatable, Sendable {
    /// Offline, or not asked yet: what was promised stays as it is.
    case unknown
    /// No trial, or one that was cancelled: nothing will be charged.
    case none
    case renews(at: Date)

    init(records: [SubscriptionRecord], accountToken: UUID?) {
        let mine = records.filter { $0.appAccountToken == nil || accountToken == nil || $0.appAccountToken == accountToken }
        guard !mine.isEmpty else { self = .unknown; return }
        guard let trial = mine.first(where: { $0.isTrial && $0.state == .subscribed }) else { self = .none; return }
        if !trial.renewalIsKnown {
            self = .unknown
        } else if trial.willRenew, let end = trial.expirationDate {
            self = .renews(at: end)
        } else {
            self = .none
        }
    }
}

/// "Your trial ends in two days": a notification on this iPhone, promised on the paywall.
enum TrialReminder {
    static let identifier = "trial-ending"
    /// Two days before the end (`TrialPlan.reminderDay`).
    static let leadTime: TimeInterval = 2 * 86_400

    static func schedule(_ plan: TrialPlan, service: any NotificationService = UserNotificationService(), locale: Locale) async {
        guard let day = plan.reminderDay, await service.requestAuthorization() else { return }
        await send(at: plan.date(ofDay: day), service: service, locale: locale)
    }

    /// Keeps the promise in step with the App Store: taken back only when StoreKit says the trial will not turn into a
    /// charge, put back when it is missing (another device, a permission given later). Never asks for permission.
    static func follow(_ state: TrialState, now: Date = .now, service: any NotificationService = UserNotificationService(), locale: Locale) async {
        switch state {
        case .unknown: return
        case .none: await cancel(service: service)
        case .renews(let end):
            let fire = end.addingTimeInterval(-leadTime)
            guard fire > now, await service.authorizationStatus() == .authorized else { return }
            await send(at: fire, service: service, locale: locale)
        }
    }

    private static func send(at date: Date, service: any NotificationService, locale: Locale) async {
        try? await service.schedule(LocalNotification(
            id: identifier, title: LocalizedText.text("trial.reminder.title", locale: locale),
            body: LocalizedText.text("trial.reminder.body", locale: locale), fireDate: date
        ))
    }

    static func cancel(service: any NotificationService = UserNotificationService()) async { await service.cancel(id: identifier) }
}
