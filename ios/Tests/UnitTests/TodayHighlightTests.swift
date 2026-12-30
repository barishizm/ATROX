@testable import ATROX
@testable import DataKit
import Foundation
import Testing

@Suite struct TodayHighlightTests {
    private let english = Locale(identifier: "en_US")
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let names = ["bench": "Bench Press", "squat": "Squat"]

    private func facts(record: RecordHighlight? = nil, improved: (String, Double)? = nil, overall: Double? = nil) -> DashboardFacts {
        DashboardFacts(
            workoutsThisWeek: 1, streak: WeekStreak(), finishedWorkouts: 12, trainedToday: false, lastRecord: record,
            mostImproved: improved.map { (exerciseId: $0.0, change: $0.1) }, overallChange: overall, goal: 3
        )
    }

    private func highlights(_ facts: DashboardFacts, unit: ATROX.WeightUnit = .kilograms) -> [TodayHighlight] {
        TodayHighlight.make(facts: facts, names: names, unit: unit, locale: english, now: now)
    }

    private func record(
        _ kind: RecordKind, _ value: Double, of id: String = "bench", daysAgo: Double = 0, lift: RecordHighlight.Lift? = nil
    ) -> RecordHighlight {
        RecordHighlight(exerciseId: id, kind: kind, value: value, date: now.addingTimeInterval(-daysAgo * 86_400), lift: lift)
    }

    @Test func aRecordAndTheLiftThatGrewMostStandSideBySide() {
        let found = highlights(facts(record: record(.weight, 102.5), improved: ("squat", 4.4), overall: 2))
        #expect(found.map(\.id) == ["record", "improved"])
        #expect(found[0].value == "102.5 kg" && found[0].name == "Bench Press")
        #expect(found[1].value == "+4" && found[1].name == "Squat")
        #expect(found[1].kind == .improved(exerciseId: "squat"))
    }

    @Test func theOverallScoreStandsInWhenNoLiftStandsOut() {
        #expect(highlights(facts(overall: 3.2)).map(\.id) == ["overall"])
        #expect(highlights(facts(improved: ("squat", 0.4), overall: 3.2)).map(\.id) == ["overall"])
        #expect(highlights(facts(overall: 0.3)).isEmpty, "a change that rounds to nothing is none")
        #expect(highlights(facts(overall: -4)).isEmpty, "a loss is no highlight")
    }

    /// As the record book writes it: what is on the bar, then how often.
    @Test func aRepetitionRecordNamesItsWeight() {
        let found = highlights(facts(record: record(.reps, 8, lift: .init(weightKg: 100, reps: 8))))[0]
        #expect(found.value == "100 kg" && found.detail == "× 8")
        let free = highlights(facts(record: record(.reps, 12, lift: .init(weightKg: 0, reps: 12))))[0]
        #expect(free.value.contains("12") && free.detail == nil)
    }

    @Test func aDeletedExerciseIsLeftOut() {
        #expect(highlights(facts(record: record(.weight, 80, of: "gone"), improved: ("gone", 6))).isEmpty)
    }

    @Test func theNoteSaysWhatTheFigureDoesNot() {
        let weight = highlights(facts(record: record(.weight, 100)))[0].note
        #expect(!weight.contains("·"))
        #expect(highlights(facts(record: record(.e1rm, 112.4)))[0].note.hasSuffix("estimated 1RM"))
        #expect(highlights(facts(record: record(.volume, 4_800)))[0].value == "4,800 kg")
        #expect(highlights(facts(record: record(.reps, 12)))[0].value.contains("12"))
        #expect(highlights(facts(record: record(.weight, 100, daysAgo: 400)))[0].note.contains("2025"), "another year is named")
    }
}
