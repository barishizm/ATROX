@testable import DataKit
import Foundation
import StrengthKit
import Testing

@Suite("Training recap")
struct TrainingRecapTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        utc.date(from: DateComponents(year: year, month: month, day: day, hour: 18))!
    }

    private func workout(_ date: Date, _ id: String = "bench", kg: Double, reps: Int = 5, sets: Int = 3) -> RecapWorkout {
        RecapWorkout(startedAt: date, duration: 3_600, lifts: [
            .init(exerciseId: id, sets: Array(repeating: SetInput(weightKg: kg, reps: reps, setType: .working, isCompleted: true), count: sets)),
        ])
    }

    @Test func countsOnlyWhatIsInsideTheYear() {
        let year = RecapPeriod.containing(date(2026, 6, 1), kind: .year, calendar: utc)
        let recap = TrainingRecapBuilder.build(
            period: year, workouts: [workout(date(2025, 12, 31), kg: 100), workout(date(2026, 1, 1), kg: 60), workout(date(2026, 12, 31), kg: 80)],
            roles: ["bench": MuscleRoles(primary: ["chest"], secondary: ["triceps"])], calendar: utc
        )
        #expect(recap.workouts == 2 && recap.trainedDays.count == 2 && recap.sets == 6 && recap.repetitions == 30)
        #expect(recap.volumeKg == 60 * 15 + 80 * 15)
        #expect(recap.duration == 7_200)
        #expect(recap.parts.count == 12 && recap.parts[0].volumeKg == 900 && recap.bestPart?.start == recap.parts[11].start)
        #expect(recap.muscles == ["chest": 6, "triceps": 3])
    }

    @Test func theTotalsAddUpEverythingAndCountTheMonths() {
        let workouts = [
            workout(date(2024, 2, 1), kg: 100), workout(date(2026, 11, 30), kg: 60),
            workout(date(2026, 12, 1), kg: 80), workout(date(2026, 12, 9), kg: 80),
        ]
        let totals = TrainingTotals.make(workouts, now: date(2026, 12, 30), calendar: utc)
        #expect(totals.workouts == 4 && totals.duration == 4 * 3_600)
        #expect(totals.volumeKg == (100 + 60 + 80 + 80) * 15)
        #expect(totals.months == [0, 0, 0, 0, 1, 2], "someone who began lately sees half a year")
    }

    @Test func aFullYearOfTotalsHasTwelveMonths() {
        let workouts = (1...12).map { workout(date(2026, $0, 3), kg: 50) }
        #expect(TrainingTotals.make(workouts, now: date(2026, 12, 30), calendar: utc).months == Array(repeating: 1, count: 12))
        #expect(TrainingTotals.make([], now: date(2026, 12, 30), calendar: utc).workouts == 0)
    }

    @Test func aMonthIsCutIntoWeeksThatCoverItOnce() {
        // October 2026 begins on a Thursday and ends on a Saturday.
        let month = RecapPeriod.containing(date(2026, 10, 10), kind: .month, calendar: utc)
        let days = (1...31).map { workout(date(2026, 10, $0), kg: 10) }
        let recap = TrainingRecapBuilder.build(period: month, workouts: days, roles: [:], calendar: utc)
        #expect(recap.parts.map(\.workouts) == [4, 7, 7, 7, 6])
        #expect(recap.parts.first?.start == month.start)
        #expect(recap.bestWeekRun == 5)
    }

    @Test func theLongestRunOfWeeksBreaksAtAnEmptyWeek() {
        let starts = [date(2026, 3, 2), date(2026, 3, 11), date(2026, 3, 20), date(2026, 4, 1), date(2026, 4, 8)]
        #expect(TrainingRecapBuilder.weekRun(starts, calendar: utc) == 3)
        #expect(TrainingRecapBuilder.weekRun([], calendar: utc) == 0)
    }

    @Test func theBiggestGainIsTheOneInPerCent() throws {
        let workouts = [
            workout(date(2026, 2, 1), kg: 60), workout(date(2026, 3, 1), kg: 65), workout(date(2026, 4, 1), kg: 75),
            workout(date(2026, 2, 2), "squat", kg: 100), workout(date(2026, 3, 2), "squat", kg: 110), workout(date(2026, 4, 2), "squat", kg: 118),
            // Two days say nothing about progress.
            workout(date(2026, 2, 3), "row", kg: 20), workout(date(2026, 4, 3), "row", kg: 80),
        ]
        let gain = try #require(TrainingRecapBuilder.gain(workouts, calendar: utc))
        #expect(gain.exerciseId == "bench")
        #expect(abs(gain.toKg / gain.fromKg - 75.0 / 60) < 0.01)
        #expect(TrainingRecapBuilder.gain([workout(date(2026, 2, 1), kg: 60)], calendar: utc) == nil)
    }

    /// 600 typed for 60 is no progress, and a lift that carries the body is measured with it.
    @Test func aTypingMistakeIsNoGainAndTheEstimateIsTheScoresOwn() throws {
        let days = [date(2026, 2, 1), date(2026, 3, 1), date(2026, 3, 8), date(2026, 4, 1)]
        let bench = zip(days, [60.0, 65, 600, 70]).map { workout($0, kg: $1) }
        let pullUps = zip(days, [2.5, 5, 7.5, 10]).map { workout($0, "pullups", kg: $1) }
        let typo = try #require(TrainingRecapBuilder.gain(bench, calendar: utc))
        #expect(abs(typo.toKg / typo.fromKg - 70.0 / 60) < 0.01)
        let gain = TrainingRecapBuilder.gain(bench + pullUps, calendar: utc) { id, set in id == "pullups" ? 80 + set.weightKg : set.weightKg }
        #expect(gain?.exerciseId == "bench")
    }

    @Test func aSeenRecapMakesRoomForTheNext() {
        let now = date(2027, 1, 3)
        let days = Set((1...10).map { ScoreCalculator.dayNumber(date(2026, 12, $0), calendar: utc) })
        #expect(RecapPeriod.suggested(on: now, trainedDays: days, calendar: utc)?.kind == .year)
        #expect(RecapPeriod.suggested(on: now, trainedDays: days, calendar: utc) { $0.kind == .year }?.kind == .month)
        #expect(RecapPeriod.suggested(on: now, trainedDays: days, calendar: utc) { _ in true } == nil)
    }

    @Test func theScoreStartsAtTheLastOneBeforeThePeriod() {
        let year = RecapPeriod.containing(date(2026, 6, 1), kind: .year, calendar: utc)
        let points = [(date(2025, 11, 1), 40.0), (date(2026, 2, 1), 45), (date(2026, 9, 1), 58)].map { ScorePoint(date: $0.0, score: $0.1) }
        let recap = TrainingRecapBuilder.build(period: year, workouts: [], roles: [:], overall: points, calendar: utc)
        #expect(recap.scoreFrom == 40 && recap.scoreTo == 58)
        let one = TrainingRecapBuilder.build(period: year, workouts: [], roles: [:], overall: [points[2]], calendar: utc)
        #expect(one.scoreFrom == nil && one.scoreTo == 58)
    }

    @Test func offersTheYearAroundNewYearAndTheMonthBeforeInItsFirstDays() {
        func days(_ month: Int, _ year: Int = 2026) -> Set<Int> {
            Set((1...10).map { ScoreCalculator.dayNumber(date(year, month, $0), calendar: utc) })
        }
        #expect(RecapPeriod.suggested(on: date(2026, 12, 14), trainedDays: days(11), calendar: utc) == nil)
        #expect(RecapPeriod.suggested(on: date(2026, 12, 15), trainedDays: days(11), calendar: utc)?.kind == .year)
        #expect(RecapPeriod.suggested(on: date(2027, 1, 10), trainedDays: days(11), calendar: utc)?.start == utc.date(from: DateComponents(year: 2026)))
        #expect(RecapPeriod.suggested(on: date(2026, 7, 3), trainedDays: days(6), calendar: utc)?.kind == .month)
        #expect(RecapPeriod.suggested(on: date(2026, 7, 6), trainedDays: days(6), calendar: utc) == nil)
        #expect(RecapPeriod.suggested(on: date(2026, 7, 3), trainedDays: [], calendar: utc) == nil)
    }
}
