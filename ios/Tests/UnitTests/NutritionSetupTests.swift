import Foundation
import Testing

@testable import ATROX

/// The first visit to the calorie tab: which pages come, what is asked, and where it goes on after a break.
@MainActor
@Suite struct NutritionSetupTests {
    private let user = UUID()
    private let defaults = UserDefaults(suiteName: "setup-\(UUID().uuidString)")!

    /// Remembers what was asked; an answered question is not open any more.
    @MainActor private final class Questions {
        var open: Set<NutritionSetupModel.Step>
        private(set) var asked: [NutritionSetupModel.Step] = []
        init(_ open: Set<NutritionSetupModel.Step>) { self.open = open }

        var permissions: NutritionPermissions {
            NutritionPermissions(
                needs: { self.open.contains($0) },
                ask: { step in
                    self.asked.append(step)
                    self.open.remove(step)
                }
            )
        }
    }

    private func flow(_ questions: Questions = Questions([]), skipped: Set<NutritionSetupModel.Step> = []) -> NutritionSetupModel {
        NutritionSetupModel(userId: user, skipped: skipped, permissions: questions.permissions, defaults: defaults)
    }

    @Test func everyOpenQuestionIsAskedOnceAndTheTargetComesLast() async {
        let questions = Questions([.photo, .voice, .water, .health])
        let model = flow(questions)
        var prepared = 0
        for _ in model.steps { await model.next { prepared += 1 } }
        #expect(questions.asked == [.photo, .voice, .water, .health])
        #expect(model.step == nil && prepared == 1, "the target is made after Health has answered")
    }

    @Test func aPageSaysWhetherTheSystemWillAsk() async {
        let model = flow(Questions([.photo]))
        #expect(model.step == .diary && !model.asks)
        await model.next()
        #expect(model.step == .photo && model.asks)
        await model.next()
        #expect(model.step == .voice && !model.asks)
        model.back()
        #expect(model.step == .photo && !model.asks, "answered already")
    }

    @Test func whatHasNothingToSayIsLeftOut() async {
        let model = flow(skipped: [.sharing, .health])
        #expect(model.steps == [.diary, .photo, .voice, .water, .recipes])
    }

    @Test func itGoesOnWhereItWasLeft() async {
        let first = flow()
        #expect(!first.canGoBack)
        for _ in 0..<3 { await first.next() }
        #expect(first.step == .sharing)
        #expect(flow().step == .sharing)
        #expect(flow(skipped: [.sharing]).step == .water, "agreed to elsewhere in the meantime")
    }

    @Test func onceSeenOnlyTheTargetIsLeft() async {
        let first = flow()
        for _ in first.steps { await first.next() }
        let again = flow()
        #expect(again.step == nil && again.progress == 1)
        #expect(NutritionSetupModel(userId: UUID(), skipped: [], permissions: Questions([]).permissions, defaults: defaults).step == .diary)
    }

    @Test func aBreakBeforeTheLastPageThatIsGoneByNowLeadsToTheTarget() async {
        let first = flow()
        for _ in 0..<6 { await first.next() }
        #expect(first.step == .health)
        #expect(flow(skipped: [.health]).step == nil)
    }
}
