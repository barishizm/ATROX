@testable import DataKit
import Foundation
import Testing

@Suite struct CardioTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func survivesTheDiaryLog() throws {
        let input = CardioInput(kind: .run, startedAt: start, minutes: 30, effort: .hard, distanceMeters: 5_200, workoutId: UUID())
        let log = input.log(weightKg: 80)
        #expect(DiaryLogLimits.isValid(log))
        #expect(log.endedAt == start.addingTimeInterval(1_800))
        #expect(CardioInput(log: log) == input)
    }

    @Test func everyKindIsAcceptedWithoutABodyWeight() {
        for kind in CardioKind.allCases {
            let log = CardioInput(kind: kind, startedAt: start, minutes: 20).log(weightKg: nil)
            #expect(DiaryLogLimits.isValid(log))
            #expect(log.amount == 0)
            #expect(CardioInput(log: log)?.kind == kind)
        }
    }

    @Test func readsRowsOfTheOldActivitySheet() throws {
        let old = DiaryLogInput(kind: .activity, at: start, amount: 310, quantity: 45, label: "Halı saha")
        let input = try #require(CardioInput(log: old))
        #expect(input.kind == .other)
        #expect(input.name == "Halı saha")
        #expect(input.effort == .moderate)
        // Saved again, it keeps its name and its number.
        let again = input.log(weightKg: 80, fallbackKcal: old.amount)
        #expect(again.label == "Halı saha")
        #expect(again.amount == 310)
    }

    @Test func otherDiaryLogsAreNotCardio() {
        #expect(CardioInput(log: DiaryLogInput(kind: .water, at: start, amount: 250)) == nil)
    }

    @Test func energyLeavesOutTheRestingPart() {
        // (3.8 - 1) MET x 80 kg x 0.5 h
        #expect(CardioMath.kcal(kind: .walk, effort: .moderate, minutes: 30, weightKg: 80) == 112)
        #expect(CardioMath.kcal(kind: .other, effort: .moderate, minutes: 30, weightKg: 80) == nil)
        #expect(CardioMath.kcal(kind: .walk, effort: .moderate, minutes: 30, weightKg: nil) == nil)
    }

    @Test func vigorousMinutesCountTwice() {
        let walk = CardioInput(kind: .walk, startedAt: start, minutes: 30)
        let run = CardioInput(kind: .run, startedAt: start, minutes: 20)
        #expect(CardioMath.goalMinutes([walk, run]) == 70)
        #expect(CardioMath.goalMinutes([]) == 0)
    }

    @Test func refusesImpossibleValues() {
        #expect(!CardioInput(kind: .run, startedAt: start, minutes: 0).isValid)
        #expect(!CardioInput(kind: .run, startedAt: start, minutes: 241).isValid)
        #expect(!CardioInput(kind: .run, startedAt: start, minutes: 30, distanceMeters: 0).isValid)
        #expect(CardioInput(kind: .run, startedAt: start, minutes: 30).isValid)
    }
}
