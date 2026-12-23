import DataKit
import Foundation
import Testing

@testable import ATROX

@MainActor
@Suite struct WorkoutWeekTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.firstWeekday = 2  // Monday
        return calendar
    }

    /// Wednesday, 9 December 2026, noon UTC.
    private let wednesday = Date(timeIntervalSince1970: 1_796_817_600)

    private func programs() async throws -> (repo: SwiftDataRoutineRepository, user: UUID, routines: [RoutineSnapshot]) {
        let repo = SwiftDataRoutineRepository(modelContainer: try DataStore.inMemory(), clock: { Date() })
        let user = UUID()
        for name in ["Push", "Pull"] {
            let routine = try await repo.create(name: "\(name) · day", notes: nil, userId: user)
            try await repo.addDay(routineId: routine.id, name: name)
        }
        return (repo, user, try await repo.all(userId: user))
    }

    @Test func dayPickerListsOnlyDaysWithExercises() async throws {
        let (repo, user, routines) = try await programs()
        #expect(DayPickerList(routines: routines).entries.isEmpty)
        let push = try #require(routines.first { $0.name.hasPrefix("Push") }?.days.first)
        _ = try await repo.addExercise(dayId: push.id, ref: .catalog("bench"), input: RoutineExerciseInput(targetSets: 3))
        let entries = DayPickerList(routines: try await repo.all(userId: user)).entries
        #expect(entries.map(\.id) == [push.id])
    }

    /// The goal, the streak, the Sunday summary and the server count Monday to Sunday; the strip shows the same week.
    @Test func aRegionThatStartsOnSundayStillGetsTheWeekThatIsCounted() {
        var american = calendar
        american.firstWeekday = 1
        let sunday = wednesday.addingTimeInterval(-3 * 86_400)
        let week = WorkoutWeek.make(today: wednesday, calendar: american, routines: [], dayByWeekday: [:], trainedDays: [])
        #expect(week.days.map(\.weekday) == [2, 3, 4, 5, 6, 7, 1])
        #expect(WeeklyActivity.counts([sunday], now: wednesday, weeks: 2, calendar: american) == [1, 0])
    }

    @Test func weekStartsOnMondayAndMarksToday() throws {
        let week = WorkoutWeek.make(today: wednesday, calendar: calendar, routines: [], dayByWeekday: [:], trainedDays: [])
        #expect(week.days.map(\.weekday) == [2, 3, 4, 5, 6, 7, 1])
        #expect(week.today?.weekday == 4)
        #expect(week.days.filter(\.isToday).count == 1)
        #expect(week.plannedCount == 0)
    }

    @Test func plannedDaysCarryTheirProgramDayAndTrainedDaysAreMarked() async throws {
        let (_, _, routines) = try await programs()
        let push = try #require(routines.first { $0.name.hasPrefix("Push") })
        let pull = try #require(routines.first { $0.name.hasPrefix("Pull") })
        let monday = ScoreCalculator.dayNumber(wednesday, calendar: calendar) - 2
        let week = WorkoutWeek.make(
            today: wednesday, calendar: calendar, routines: routines,
            dayByWeekday: [2: push.days[0].id, 4: pull.days[0].id, 6: UUID()], trainedDays: [monday]
        )
        #expect(week.days[0].planned == WorkoutWeek.Planned(routineId: push.id, dayId: push.days[0].id, name: "Push"))
        #expect(week.today?.planned?.name == "Pull")
        // A weekday pointing at a deleted day plans nothing.
        #expect(week.days[4].planned == nil)
        #expect(week.plannedCount == 2)
        #expect(week.days[0].trained && week.trainedCount == 1)
    }

    @Test func nextPlannedWrapsRoundTheWeek() async throws {
        let (_, _, routines) = try await programs()
        let push = try #require(routines.first { $0.name.hasPrefix("Push") })
        let week = WorkoutWeek.make(
            today: wednesday, calendar: calendar, routines: routines, dayByWeekday: [2: push.days[0].id], trainedDays: []
        )
        // From Wednesday the next planned day is the Monday at the start of the strip.
        #expect(week.nextPlanned(after: 4)?.weekday == 2)
        // A week with a single planned day points back at itself from that day.
        #expect(week.nextPlanned(after: 2) == nil)
    }
}
