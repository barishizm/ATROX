import DataKit
import DesignSystem
import Foundation
import Testing

@testable import ATROX

@Suite struct WeeklySummaryPresenterTests {
    private let en = Locale(identifier: "en")
    private let tr = Locale(identifier: "tr")
    private let names = ["bench": "Bench Press"]

    private func summary(workouts: Int = 3, records: Int = 1) -> WeeklySummary {
        let calendar = Calendar(identifier: .gregorian)
        let period = WeekPeriod.containing(Date(timeIntervalSince1970: 1_800_000_000), calendar: calendar)
        return WeeklySummary(
            period: period, workouts: workouts, goal: 4, totalSets: workouts * 12, previousSets: 30, volumeChange: workouts > 0 ? 20 : nil,
            records: (0..<records).map { _ in RecordHighlight(exerciseId: "bench", kind: .e1rm, value: 100, date: period.start) },
            overallScore: workouts > 0 ? 54.4 : nil, overallChange: workouts > 0 ? 2.6 : nil,
            exerciseChanges: workouts > 0 ? [WeeklyScoreChange(key: "bench", change: 3.2)] : [],
            topGroup: workouts > 0 ? .chest : nil, neglectedGroups: workouts > 0 ? [.legs] : []
        )
    }

    @Test func fullWeekHasEveryCardWithoutUnresolvedKeysInBothLanguages() {
        for locale in [en, tr] {
            let cards = WeeklySummaryPresenter.cards(for: summary(), names: names, locale: locale, insight: nil)
            #expect(cards.map(\.kind) == [.workouts, .volume, .records, .scores, .muscles])
            for card in cards {
                for text in [card.title, card.value] + card.lines {
                    #expect(!text.contains("weekly."), "unresolved key in \(locale.identifier): \(text)")
                    #expect(text.range(of: "%[@d]|%lld", options: .regularExpression) == nil, "unfilled format in \(locale.identifier): \(text)")
                }
            }
        }
    }

    @Test func workoutCardShowsProgressAgainstTheGoal() {
        let cards = WeeklySummaryPresenter.cards(for: summary(workouts: 3), names: names, locale: en, insight: nil)
        #expect(cards.first?.value == "3/4")
        #expect(cards.first?.lines == ["1 to go"])
        let scores = cards.first { $0.kind == .scores }
        #expect(scores?.value == "+3")
        #expect(scores?.lines.contains("Bench Press: +3") == true)
    }

    @Test func anEmptyWeekHasNoCardsToLeafThrough() {
        #expect(WeeklySummaryPresenter.cards(for: summary(workouts: 0, records: 0), names: names, locale: tr, insight: nil).isEmpty)
    }

    @Test func everyExerciseHasOneRecordAndADeletedOneNone() {
        var week = summary(records: 0)
        week.records = [
            RecordHighlight(exerciseId: "bench", kind: .e1rm, value: 116, date: week.period.start),
            RecordHighlight(exerciseId: "bench", kind: .weight, value: 100, date: week.period.start, lift: .init(weightKg: 100, reps: 5)),
            RecordHighlight(exerciseId: "gone", kind: .weight, value: 60, date: week.period.start),
        ]
        let rows = WeeklySummaryPresenter.records(week, names: names, unit: .kilograms, locale: en)
        #expect(rows.map(\.name) == ["Bench Press"] && rows.first?.kind == .weight)
        #expect(rows.first?.value == "100 kg" && rows.first?.detail == "× 5")
    }

    @Test func theMostTrainedGroupLeadsAndTheMissedOnesCloseTheList() {
        var week = summary()
        week.groupSets = [.legs: 4, .chest: 12.5]
        let rows = WeeklySummaryPresenter.groups(week, locale: en)
        #expect(rows.count == VolumeBucket.allCases.count)
        #expect(rows.prefix(2).map(\.label) == ["Chest", "Legs"] && rows.first?.text == "12.5")
        #expect(rows.dropFirst(2).allSatisfy { $0.value == 0 && !$0.isMain })
    }

    @Test func theCoachCardAppearsOnlyWhileLoadingOrWithAComment() {
        let loading = WeeklySummaryPresenter.cards(for: summary(), names: names, locale: en, insight: nil, coach: .loading)
        #expect(loading.last?.kind == .coach && loading.last?.isLoading == true && loading.last?.lines.isEmpty == true)
        let ready = WeeklySummaryPresenter.cards(for: summary(), names: names, locale: en, insight: nil, coach: .text("Solid week."))
        #expect(ready.last?.kind == .coach && ready.last?.lines == ["Solid week."] && ready.last?.isLoading == false)
    }

    @Test func notificationTextFollowsTheWeek() {
        #expect(WeeklySummaryPresenter.notification(for: summary(workouts: 3, records: 2), locale: en).body == "3 of 4 workouts and 2 new records this week.")
        #expect(WeeklySummaryPresenter.notification(for: summary(workouts: 3, records: 0), locale: tr).body == "Bu hafta 3/4 antrenman.")
        let empty = WeeklySummaryPresenter.notification(for: summary(workouts: 0, records: 0), locale: en)
        #expect(empty.body == "A quiet week. See your summary.")
        #expect(WeeklySummaryPresenter.notification(for: nil, locale: en).body == empty.body)
    }
}
