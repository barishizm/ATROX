import DataKit
import DesignSystem
import Foundation
import Testing

@testable import ATROX

@MainActor
@Suite struct RecoveryTests {
    /// Wednesday, 9 December 2026, noon UTC.
    private let now = Date(timeIntervalSince1970: 1_796_817_600)
    private let english = Locale(identifier: "en_GB")
    private let turkish = Locale(identifier: "tr_TR")
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func rest(_ hoursLeft: Double, trainedAgo: Double = 1) -> MuscleRecovery {
        MuscleRecovery(
            trainedAt: now.addingTimeInterval(-trainedAgo * 3600), readyAt: now.addingTimeInterval(hoursLeft * 3600), longestRest: 72 * 3600
        )
    }

    private func report(_ muscles: [String: MuscleRecovery]) -> RecoveryReport { RecoveryReport(muscles: muscles, hasTraining: true) }

    // MARK: Words

    @Test func aTimeIsGivenToTheHourAndNeverTooSoon() {
        let quarterPast = now.addingTimeInterval(3 * 3600 + 900)
        #expect(RecoveryFormat.roundedUp(quarterPast, calendar: calendar) == now.addingTimeInterval(4 * 3600))
        #expect(RecoveryFormat.roundedUp(now, calendar: calendar) == now)
        #expect(RecoveryFormat.ready(at: quarterPast, now: now, locale: english, calendar: calendar) == "Today 16:00")
        #expect(RecoveryFormat.ready(at: quarterPast, now: now, locale: turkish, calendar: calendar) == "Bugün 16:00")
    }

    @Test func tomorrowAndLaterDaysHaveTheirNames() {
        func text(_ hours: Double, _ locale: Locale) -> String {
            RecoveryFormat.ready(at: now.addingTimeInterval(hours * 3600), now: now, locale: locale, calendar: calendar)
        }
        #expect(text(20, turkish).hasPrefix("Yarın"))
        #expect(text(47, turkish).hasPrefix("Cuma"))
        #expect(text(47, english).hasPrefix("Friday"))
        // Rounded over midnight it belongs to the next day.
        #expect(text(11.5, english).hasPrefix("Tomorrow"))
    }

    /// Counted in days of the calendar: noon today is one day after eleven last night.
    @Test func theLastWorkoutIsSoManyDaysAgo() {
        func text(_ hours: Double, _ locale: Locale) -> String {
            RecoveryFormat.daysAgo(now.addingTimeInterval(-hours * 3600), now: now, locale: locale, calendar: calendar)
        }
        #expect([2, 13, 40, 24 * 9].map { text($0, turkish) } == ["Bugün", "Dün", "2 gün önce", "9 gün önce"])
        #expect([2, 13, 40, 24 * 9].map { text($0, english) } == ["Today", "Yesterday", "2 days ago", "9 days ago"])
    }

    // MARK: Figure

    @Test func onlyRestingMusclesAreLitAndTheMostTiredBrightest() throws {
        let lit = report(["chest": rest(60), "biceps": rest(5), "calves": rest(-3)]).intensities(at: now)
        #expect(Set(lit.keys) == [.chest, .biceps])
        let (chest, biceps) = (try #require(lit[.chest]), try #require(lit[.biceps]))
        #expect(chest > biceps && biceps >= 0.4 && chest <= 1)
    }

    // MARK: A program day

    private let roles = ["bench": MuscleRoles(primary: ["chest"], secondary: ["triceps"]), "squat": MuscleRoles(primary: ["quadriceps"])]

    private func program() async throws -> RoutineSnapshot {
        let store = SwiftDataRoutineRepository(modelContainer: try DataStore.inMemory(), clock: { Date() })
        let user = UUID()
        let routine = try await store.create(name: "Program", notes: nil, userId: user)
        for (name, lift) in [("Push", "bench"), ("Legs", "squat")] {
            let day = try await store.addDay(routineId: routine.id, name: name)
            _ = try await store.addExercise(dayId: day.id, ref: .catalog(lift), input: RoutineExerciseInput(targetSets: 3))
        }
        return try #require(try await store.all(userId: user).first)
    }

    @Test func aTiredDayNamesItsMusclesAndTheDayThatCouldBeTrained() async throws {
        let routine = try await program()
        let push = try #require(routine.days.first { $0.name == "Push" }), legs = try #require(routine.days.first { $0.name == "Legs" })
        let tired = report(["chest": rest(30), "triceps": rest(40)])
        let day = try #require(DayRecovery.make(for: push, in: [routine], report: tired, roles: roles, now: now))
        // The triceps only help: they neither count nor decide the time.
        #expect(day.tired == [.chest] && day.readyAt == now.addingTimeInterval(30 * 3600))
        #expect(day.alternative == .init(routineId: routine.id, dayId: legs.id, name: "Legs"))
    }

    @Test func aReadyOrNearlyReadyDayHasNothingToSay() async throws {
        let routine = try await program()
        let push = try #require(routine.days.first { $0.name == "Push" })
        let day = try #require(DayRecovery.make(for: push, in: [routine], report: report(["chest": rest(6)]), roles: roles, now: now))
        #expect(day.tired.isEmpty && day.readyAt == nil && day.alternative == nil)
        #expect(DayRecovery.make(for: push, in: [routine], report: .empty, roles: roles, now: now) == nil, "no training yet")
        #expect(DayRecovery.make(for: push, in: [routine], report: report([:]), roles: [:], now: now) == nil, "only own exercises")
    }

    @Test func noAlternativeWhenEveryDayIsTired() async throws {
        let routine = try await program()
        let push = try #require(routine.days.first { $0.name == "Push" })
        let all = report(["chest": rest(30), "quadriceps": rest(50)])
        #expect(DayRecovery.make(for: push, in: [routine], report: all, roles: roles, now: now)?.alternative == nil)
    }

    // MARK: After a workout

    @Test func theSummaryNamesOnlyWhatThisWorkoutTrained() throws {
        let ended = now.addingTimeInterval(-3600)
        let all = report(["chest": rest(50), "shoulders": rest(30), "quadriceps": rest(20, trainedAgo: 30)])
        let rested = try #require(AfterWorkout.rest(all, endedAt: ended, now: now))
        #expect(rested.muscles == [.chest, .shoulders] && rested.readyAt == now.addingTimeInterval(50 * 3600))
        #expect(AfterWorkout.rest(.empty, endedAt: ended, now: now) == nil)
    }
}
