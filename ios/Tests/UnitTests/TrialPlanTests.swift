import DataKit
import Foundation
import Testing

@testable import ATROX

struct TrialPlanTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func product(trial: Int?, eligible: Bool = true) -> PurchaseProduct {
        PurchaseProduct(
            id: ProProduct.yearly, displayName: "Yearly", displayPrice: "$59.99", price: 59.99, period: .year, trialDays: trial,
            isTrialEligible: eligible
        )
    }

    @Test func onlyATrialThatCanStillBeUsedIsAPlan() {
        #expect(TrialPlan(product: product(trial: 7), now: start)?.days == 7)
        #expect(TrialPlan(product: product(trial: 7, eligible: false), now: start) == nil)
        #expect(TrialPlan(product: product(trial: nil), now: start) == nil)
        #expect(TrialPlan(product: nil, now: start) == nil)
    }

    @Test func theReminderComesTwoDaysBeforeTheEnd() throws {
        let week = try #require(TrialPlan(product: product(trial: 7), now: start))
        #expect(week.reminderDay == 5)
        let short = try #require(TrialPlan(product: product(trial: 3), now: start))
        #expect(short.reminderDay == nil)
    }

    @Test func theReminderIsScheduledOnlyWithPermission() async throws {
        let plan = try #require(TrialPlan(product: product(trial: 7), now: start))
        let allowed = RecordingNotifications(allows: true), denied = RecordingNotifications(allows: false)
        await TrialReminder.schedule(plan, service: allowed, locale: Locale(identifier: "en"))
        await TrialReminder.schedule(plan, service: denied, locale: Locale(identifier: "en"))
        let sent = try #require(await allowed.scheduled.first)
        #expect(sent.id == TrialReminder.identifier)
        #expect(sent.fireDate == plan.date(ofDay: 5))
        #expect(!sent.title.hasPrefix("trial."))
        #expect(await denied.scheduled.isEmpty)
    }

    private func trial(renews: Bool = true, known: Bool = true, isTrial: Bool = true) -> SubscriptionRecord {
        SubscriptionRecord(
            productID: ProProduct.yearly, state: .subscribed, expirationDate: start.addingTimeInterval(7 * 86_400),
            gracePeriodExpirationDate: nil, isTrial: isTrial, willRenew: renews, appAccountToken: nil, renewalIsKnown: known
        )
    }

    @Test func onlyADefiniteAnswerChangesThePromise() {
        #expect(TrialState(records: [], accountToken: nil) == .unknown)
        #expect(TrialState(records: [trial(renews: false, known: false)], accountToken: nil) == .unknown)
        #expect(TrialState(records: [trial(renews: false)], accountToken: nil) == .none)
        #expect(TrialState(records: [trial(isTrial: false)], accountToken: nil) == .none)
        #expect(TrialState(records: [trial()], accountToken: nil) == .renews(at: start.addingTimeInterval(7 * 86_400)))
    }

    @Test func theReminderFollowsTheAppStore() async throws {
        let locale = Locale(identifier: "en")
        let notifications = RecordingNotifications(allows: true)
        let end = start.addingTimeInterval(7 * 86_400)
        await TrialReminder.follow(.renews(at: end), now: start, service: notifications, locale: locale)
        #expect(await notifications.scheduled.first?.fireDate == end.addingTimeInterval(-2 * 86_400))
        // Offline: what was promised stays.
        await TrialReminder.follow(.unknown, now: start, service: notifications, locale: locale)
        #expect(await notifications.scheduled.count == 1)
        await TrialReminder.follow(.none, now: start, service: notifications, locale: locale)
        #expect(await notifications.scheduled.isEmpty)
        // Too late to be of use.
        await TrialReminder.follow(.renews(at: end), now: end.addingTimeInterval(-86_400), service: notifications, locale: locale)
        #expect(await notifications.scheduled.isEmpty)
    }
}

private actor RecordingNotifications: NotificationService {
    private(set) var scheduled: [LocalNotification] = []
    private let allows: Bool
    init(allows: Bool) { self.allows = allows }
    func authorizationStatus() async -> NotificationAuthorization { allows ? .authorized : .denied }
    func requestAuthorization() async -> Bool { allows }
    func schedule(_ notification: LocalNotification) async throws { scheduled.append(notification) }
    func cancel(id: String) async { scheduled.removeAll { $0.id == id } }
}
