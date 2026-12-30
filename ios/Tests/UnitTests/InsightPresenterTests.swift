import DataKit
import DesignSystem
import Foundation
import Testing

@testable import ATROX

@Suite struct InsightPresenterTests {
    private let en = Locale(identifier: "en")
    private let tr = Locale(identifier: "tr")
    private let names = ["bench": "Bench Press", "row": "Barbell Row"]

    private func insight(_ kind: InsightKind, subject: String = "bench", payload: InsightPayload) -> Insight {
        Insight(
            id: UUID(), kind: kind, subject: subject, severity: .mild, priority: 50, action: .askCoach, payload: payload,
            isActive: true, detectedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }

    private var samples: [Insight] {
        [
            insight(.plateau, payload: InsightPayload(subjects: ["bench"], values: ["sessions": 9, "weeks": 6])),
            insight(.progressFast, payload: InsightPayload(subjects: ["bench"], values: ["observed_pct": 4.2, "expected_pct": 2.1])),
            insight(.progressSlow, payload: InsightPayload(subjects: ["bench"], values: ["observed_pct": 0.3, "expected_pct": 2.1])),
            insight(.neglectedMuscle, subject: "lats", payload: InsightPayload(subjects: ["lats"], muscles: ["lats"], values: ["weekly_average": 8.5])),
            insight(.pushPull, subject: "push_pull", payload: InsightPayload(values: ["push_sets": 40, "pull_sets": 18], variant: "pull_behind")),
            insight(.pushPull, subject: "push_pull", payload: InsightPayload(values: ["push_sets": 12, "pull_sets": 30], variant: "push_behind")),
            insight(.comeback, subject: "global", payload: InsightPayload(values: ["days": 21])),
            insight(.bodyweightStale, subject: "global", payload: InsightPayload(values: ["days": 90])),
            insight(.repRangeStuck, subject: "global", payload: InsightPayload(values: ["share": 0.91], variant: "strength")),
            insight(.repRangeStuck, subject: "global", payload: InsightPayload(values: ["share": 0.91], variant: "hypertrophy")),
            insight(.repRangeStuck, subject: "global", payload: InsightPayload(values: ["share": 0.91], variant: "endurance")),
            insight(.imbalance, subject: "ratio_rule.push_pull", payload: InsightPayload(subjects: ["row"], variant: "ratio_rule.push_pull.pull_behind")),
            insight(.imbalance, subject: "ratio_rule.squat_deadlift", payload: InsightPayload(variant: "ratio_rule.squat_deadlift.hinge_behind")),
            insight(.imbalance, subject: "conditional_residual.bench", payload: InsightPayload(variant: "conditional_residual.bench.below_expected")),
            insight(.imbalance, subject: "conditional_residual.squat", payload: InsightPayload(variant: "conditional_residual.squat.above_expected")),
            insight(.imbalance, subject: "left_right.row", payload: InsightPayload(subjects: ["row"], values: ["magnitude": 0.12],
                variant: "left_right.left_behind")),
            insight(.imbalance, subject: "other", payload: InsightPayload(variant: "something.new")),
        ]
    }

    @Test func everyInsightHasResolvedTextInBothLanguages() {
        for locale in [en, tr] {
            for sample in samples {
                let item = InsightPresenter.item(for: sample, names: names, locale: locale)
                for text in [item.title, item.body, item.actionTitle, item.coachPrompt] {
                    #expect(!text.isEmpty)
                    #expect(!text.contains("insight."), "unresolved key in \(locale.identifier): \(text)")
                    #expect(!text.contains("%@") && !text.contains("%lld") && !text.contains("$@"), "unfilled format in \(locale.identifier): \(text)")
                }
            }
        }
    }

    @Test func textNamesTheSubjectAndKeepsNumbers() {
        let plateau = InsightPresenter.item(for: samples[0], names: names, locale: en)
        #expect(plateau.title.contains("Bench Press"))
        #expect(plateau.body.contains("6") && !plateau.body.contains("9"), "the weeks looked at, not every session ever done")
        let pace = InsightPresenter.item(for: samples[1], names: names, locale: en)
        #expect(pace.body.contains("+4.2%") && pace.body.contains("+2.1%"))
        let neglected = InsightPresenter.item(for: samples[3], names: names, locale: tr)
        #expect(neglected.title.contains("Kol") == false && neglected.body.contains("8,5"))
        let side = InsightPresenter.item(for: samples[15], names: names, locale: en)
        #expect(side.title.contains("left") && side.title.contains("Barbell Row") && side.body.contains("12%"))
    }

    @Test func pushPullTitleFollowsTheWeakSideAndRatioNamesBothGroups() {
        let pull = InsightPresenter.item(for: samples[4], names: names, locale: en)
        let push = InsightPresenter.item(for: samples[5], names: names, locale: en)
        #expect(pull.title != push.title && pull.title.contains("Pulling"))
        let ratio = InsightPresenter.item(for: samples[11], names: names, locale: en)
        #expect(ratio.title.contains("pulling") && ratio.title.contains("pushing"))
    }

    @Test func aSentenceThatOpensWithALiftStartsWithACapital() {
        #expect(InsightPresenter.item(for: samples[13], names: names, locale: tr).title.hasPrefix("Bench press"))
        #expect(InsightPresenter.item(for: samples[11], names: names, locale: tr).title.hasPrefix("Çekiş"))
        #expect(InsightPresenter.item(for: samples[13], names: names, locale: en).title.hasPrefix("Your bench press"))
    }

    @Test func coachPromptQuotesTheTitle() {
        let item = InsightPresenter.item(for: samples[0], names: names, locale: en)
        #expect(item.coachPrompt.contains(item.title))
    }

    // MARK: Pictures

    private func rows(_ picture: InsightPicture?) -> [MiniCompare.Row] {
        guard case .compare(let rows, _) = picture?.content else { return [] }
        return rows
    }

    @Test func thePictureSetsTheFindingBesideItsMeasure() {
        let missed = InsightPresenter.picture(of: samples[3], evidence: InsightEvidence(), locale: en)
        #expect(rows(missed).map(\.value) == [0, 8.5])
        #expect(rows(missed).map(\.isMain) == [true, false], "the week that is missing is the news")
        let pace = InsightPresenter.picture(of: samples[1], evidence: InsightEvidence(), locale: en)
        #expect(rows(pace).map(\.text) == ["+4.2%", "+2.1%"])
        let range = InsightPresenter.picture(of: samples[8], evidence: InsightEvidence(), locale: en)
        #expect(rows(range).map(\.text) == ["91%", "9%"])
    }

    @Test func theSideThatTrailsIsTheOneLitUp() {
        let pull = InsightPresenter.picture(of: samples[4], evidence: InsightEvidence(), locale: en)
        #expect(rows(pull).first { $0.isMain }?.value == 18)
        let push = InsightPresenter.picture(of: samples[5], evidence: InsightEvidence(), locale: en)
        #expect(rows(push).first { $0.isMain }?.value == 12)
        let side = InsightPresenter.picture(of: samples[15], evidence: InsightEvidence(), locale: en)
        #expect(rows(side).map(\.text) == ["88%", "100%"] && rows(side).first?.isMain == true)
    }

    /// A curve needs three days to have a shape; a finding without numbers has no picture at all.
    @Test func aFindingWithoutNumbersHasNoPicture() {
        #expect(InsightPresenter.picture(of: samples[0], evidence: InsightEvidence(), locale: en) == nil)
        #expect(InsightPresenter.picture(of: samples[6], evidence: InsightEvidence(), locale: en) == nil)
        #expect(InsightPresenter.picture(of: samples[7], evidence: InsightEvidence(), locale: en) == nil)
        #expect(InsightPresenter.picture(of: samples[11], evidence: InsightEvidence(), locale: en) == nil)
        #expect(InsightPresenter.picture(of: samples[16], evidence: InsightEvidence(), locale: en) == nil)
    }

    @Test func theHeadNamesWhatTheFindingIsAbout() {
        let evidence = InsightEvidence(thumbnails: ["bench": "bench.jpg"])
        #expect(InsightPresenter.subject(of: samples[3], evidence: evidence) == .muscle(.lats))
        #expect(InsightPresenter.subject(of: samples[0], evidence: evidence) == .exercise("bench.jpg"))
        #expect(InsightPresenter.subject(of: samples[0], evidence: InsightEvidence()) == .exercise(nil))
        guard case .symbol = InsightPresenter.subject(of: samples[6], evidence: evidence) else {
            Issue.record("a break is about no muscle and no exercise")
            return
        }
    }

    /// The muscles of a balance finding come from A to Z; the first of them may be one that hardly shows on the figure.
    @Test func ofSeveralMusclesTheLargestIsShown() {
        let finding = insight(.imbalance, payload: InsightPayload(muscles: ["lower_back", "quadriceps"], variant: "conditional_residual.bench.above_expected"))
        #expect(InsightPresenter.subject(of: finding, evidence: InsightEvidence()) == .muscle(.quadriceps))
        let small = insight(.imbalance, payload: InsightPayload(muscles: ["lower_back"], variant: "conditional_residual.bench.above_expected"))
        #expect(InsightPresenter.subject(of: small, evidence: InsightEvidence()) == .muscle(.lowerBack))
    }

    @Test func eachKindHasAnIconAndAnAction() {
        for kind in InsightKind.allCases {
            let sample = samples.first { $0.kind == kind }
            #expect(sample != nil, "no sample for \(kind)")
            if let sample { #expect(!InsightPresenter.item(for: sample, names: names, locale: en).icon.isEmpty) }
        }
    }
}
