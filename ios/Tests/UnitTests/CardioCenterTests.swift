@testable import ATROX
import DataKit
import Foundation
import Testing

@MainActor
@Suite struct CardioCenterTests {
    private let userId = UUID()
    /// A Wednesday, at noon in UTC.
    private let now = Date(timeIntervalSince1970: 1_800_446_400)
    private let health = FakeHealthService()
    private let defaults = UserDefaults(suiteName: "cardio-tests-\(UUID().uuidString)")!
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func center(_ diary: any DiaryRepository, weightKg: Double? = 80, now: Date? = nil) async -> CardioCenter {
        let moment = now ?? self.now
        let center = CardioCenter(defaults: defaults, calendar: calendar) { moment }
        center.source = { [userId, health] in
            CardioCenter.Source(userId: userId, diary: diary, health: health, weightKg: weightKg, usesMiles: false)
        }
        await center.load()
        return center
    }

    private func diary() throws -> SwiftDataDiaryRepository { SwiftDataDiaryRepository(modelContainer: try DataStore.inMemory()) }

    @Test func savesEditsAndDeletesAlsoInHealth() async throws {
        let center = await center(try diary())
        #expect(await center.save(CardioInput(kind: .walk, startedAt: now, minutes: 30)))
        let saved = try #require(center.sessions.first)
        #expect(saved.kcal == 112)
        #expect(await health.cardio[saved.id]?.kind == .walk)

        var changed = saved.input
        changed.kind = .bike
        #expect(await center.save(changed, id: saved.id))
        #expect(center.sessions.count == 1)
        #expect(center.usualKind == .bike)
        #expect(await health.cardio[saved.id]?.kind == .bike)

        #expect(await center.delete(saved.id))
        #expect(center.sessions.isEmpty)
        #expect(await health.cardio.isEmpty)
    }

    @Test func refusesWhatCannotBeLogged() async throws {
        let center = await center(try diary())
        #expect(await !center.save(CardioInput(kind: .walk, startedAt: now, minutes: 0)))
        #expect(center.sessions.isEmpty)
    }

    @Test func theWeekStartsOnMonday() async throws {
        let center = await center(try diary())
        let week = WeekPeriod.containing(now, calendar: calendar)
        _ = await center.save(CardioInput(kind: .walk, startedAt: week.start, minutes: 10))
        _ = await center.save(CardioInput(kind: .walk, startedAt: week.start.addingTimeInterval(-60), minutes: 20))
        #expect(center.thisWeek.map(\.input.minutes) == [10])
        #expect(center.sessions.count == 2)
    }

    @Test func theWeeksBeforeStandBesideThisOneAndTheMonthsBelow() async throws {
        let center = await center(try diary())
        #expect(center.weeks(3).map(\.minutes) == [0, 0, 0] && center.months.isEmpty)
        let monday = WeekPeriod.containing(now, calendar: calendar).start
        _ = await center.save(CardioInput(kind: .walk, startedAt: now, minutes: 10))
        _ = await center.save(CardioInput(kind: .run, startedAt: monday.addingTimeInterval(-60), minutes: 20))
        _ = await center.save(CardioInput(kind: .walk, startedAt: monday.addingTimeInterval(-40 * 86_400), minutes: 30))
        #expect(center.weeks(3).map(\.minutes) == [0, 40, 10])
        #expect(center.weeks(3).last?.kcal == center.thisWeek.first?.kcal)
        let months = center.months
        #expect(months.flatMap(\.sessions) == center.sessions)
        #expect(months.count > 1 && months.map(\.start) == months.map(\.start).sorted(by: >))
    }

    /// The small bars add up to the number beside them: a vigorous minute counts twice in both.
    @Test func theDaysOfTheWeekAddUpToItsMinutes() async throws {
        let center = await center(try diary())
        #expect(center.minutesThisWeek == [0, 0, 0, 0, 0, 0, 0])
        let monday = WeekPeriod.containing(now, calendar: calendar).start
        _ = await center.save(CardioInput(kind: .walk, startedAt: monday.addingTimeInterval(3_600), minutes: 10))
        _ = await center.save(CardioInput(kind: .walk, startedAt: monday.addingTimeInterval(7_200), minutes: 5))
        _ = await center.save(CardioInput(kind: .run, startedAt: now, minutes: 20))
        _ = await center.save(CardioInput(kind: .walk, startedAt: monday.addingTimeInterval(-3_600), minutes: 60))
        #expect(center.minutesThisWeek == [15, 0, 40, 0, 0, 0, 0])
        #expect(center.minutesThisWeek.reduce(0, +) == CardioMath.goalMinutes(center.thisWeek.map(\.input)))
    }

    @Test func aRunningSessionSurvivesARestart() async throws {
        let store = try diary()
        let workout = UUID()
        await center(store).start(.row, workoutId: workout)
        let later = await center(store, now: now.addingTimeInterval(1_500))
        let running = try #require(later.running)
        #expect(running.kind == .row)
        #expect(running.workoutId == workout)
        #expect(running.minutes(now: now.addingTimeInterval(1_500)) == 25)
        // Forgotten overnight, or stopped at once: still something that can be saved.
        #expect(running.minutes(now: now.addingTimeInterval(86_400)) == 240)
        #expect(running.minutes(now: now) == 1)
        later.discardRunning()
        #expect(await center(store).running == nil)
    }

    @Test func theWeeklyGoalIsTheUsersOwn() async throws {
        let store = try diary()
        let first = await center(store)
        #expect(first.weeklyGoal == 150)
        first.setWeeklyGoal(90)
        #expect(first.weeklyGoal == 90)
        #expect(await center(store).weeklyGoal == 90)
        first.setWeeklyGoal(5_000)
        #expect(first.weeklyGoal == 600)
        first.setWeeklyGoal(0)
        #expect(first.weeklyGoal == 10)
        first.source = { nil }
        await first.load()
        #expect(first.weeklyGoal == 150)
    }

    @Test func signedOutThereIsNothing() async throws {
        let center = await center(try diary())
        _ = await center.save(CardioInput(kind: .walk, startedAt: now, minutes: 30))
        center.start(.walk)
        center.source = { nil }
        await center.load()
        #expect(center.sessions.isEmpty)
        #expect(center.running == nil)
        #expect(!center.isLoaded)
    }

    @Test func distanceFollowsTheUnits() {
        let miles = CardioFormat(locale: Locale(identifier: "en_US"), usesMiles: true)
        #expect(abs(miles.distance(fromMeters: miles.meters(fromDistance: 3.1)) - 3.1) < 0.0001)
        #expect(CardioFormat(locale: Locale(identifier: "tr_TR"), usesMiles: false).meters(fromDistance: 5) == 5_000)
    }
}
