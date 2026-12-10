import DataKit
import Foundation
import Testing

@testable import ATROX

/// The history the center reads; tests change it between refreshes like the app's saves do.
private actor HistoryBox {
    var history = ActivityHistory()
    func set(_ new: ActivityHistory) { history = new }
}

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

private let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 12))!

private func hoursAgo(_ hours: Double) -> Date { now.addingTimeInterval(-hours * 3600) }

@MainActor
struct RewardCenterTests {
    private func makeCenter(_ box: HistoryBox, enabled: Bool = true) async -> RewardCenter {
        let center = RewardCenter(celebrationsEnabled: enabled, calendar: calendar, now: { now })
        await center.configure(userId: UUID()) { (await box.history, 2000) }
        return center
    }

    @Test func theFirstLoadIsQuiet() async {
        let box = HistoryBox()
        await box.set(ActivityHistory(foods: [hoursAgo(1)], weighIns: [hoursAgo(2)]))
        let center = await makeCenter(box)
        #expect(center.isLoaded)
        #expect(center.snapshot.ledger.total == XPRules.meal + XPRules.weighIn)
        #expect(center.current == nil)
        #expect(center.lastChange == nil)
    }

    @Test func aLoggedMealShowsItsXPThenTheStreak() async throws {
        let box = HistoryBox()
        let center = await makeCenter(box)
        await box.set(ActivityHistory(foods: [hoursAgo(0.1)]))
        await center.didLog()
        #expect(center.current == .xp(gained: XPRules.meal, source: .meal, goals: [], perfectDay: false))
        #expect(center.lastChange?.gainedXP == XPRules.meal)

        center.dismissCurrent()
        #expect(center.current == nil)
        try await Task.sleep(for: .milliseconds(400))
        guard case .streak(let days, _) = center.current else {
            Issue.record("Expected the streak moment, got \(String(describing: center.current))")
            return
        }
        #expect(days == 1)
    }

    @Test func quietRefreshesMoveTheNumbersWithoutAMoment() async {
        let box = HistoryBox()
        let center = await makeCenter(box)
        await box.set(ActivityHistory(foods: [hoursAgo(0.1)]))
        await center.refreshQuietly()
        #expect(center.snapshot.ledger.total == XPRules.meal)
        #expect(center.current == nil)
        // The change was already counted, so logging nothing new afterwards has nothing to show either.
        await center.didLog()
        #expect(center.current == nil)
    }

    @Test func aDeletionIsNotCelebrated() async {
        let box = HistoryBox()
        await box.set(ActivityHistory(foods: [hoursAgo(1), hoursAgo(2)]))
        let center = await makeCenter(box)
        await box.set(ActivityHistory(foods: [hoursAgo(1)]))
        await center.didLog()
        #expect(center.snapshot.ledger.total == XPRules.meal)
        #expect(center.current == nil)
    }

    @Test func heldMomentsWaitAndTheXPToastIsDroppedOnRelease() async {
        let box = HistoryBox()
        let center = await makeCenter(box)
        center.hold()
        await box.set(ActivityHistory(workouts: [hoursAgo(0.1)]))
        await center.didLog()
        #expect(center.current == nil)
        #expect(center.lastChange?.gainedXP == XPRules.workout)

        center.release()
        guard case .streak = center.current else {
            Issue.record("Expected the streak moment first after release, got \(String(describing: center.current))")
            return
        }
    }

    @Test func turnedOffCelebrationsStillCount() async {
        let box = HistoryBox()
        let center = await makeCenter(box, enabled: false)
        await box.set(ActivityHistory(foods: [hoursAgo(0.1)]))
        await center.didLog()
        #expect(center.snapshot.ledger.total == XPRules.meal)
        #expect(center.current == nil)
    }

    @Test func aNewUserStartsFromNothingWithoutCelebrating() async {
        let box = HistoryBox()
        let center = await makeCenter(box)
        await box.set(ActivityHistory(workouts: [hoursAgo(1)]))
        await center.configure(userId: UUID()) { (await box.history, 2000) }
        #expect(center.snapshot.ledger.total == XPRules.workout)
        #expect(center.current == nil)

        center.reset()
        #expect(!center.isLoaded)
        #expect(center.snapshot.ledger.total == 0)
    }
}
