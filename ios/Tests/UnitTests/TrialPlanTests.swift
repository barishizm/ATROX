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
