import DataKit
import Foundation
import SwiftUI
import Testing

@testable import ATROX

/// Onboarding part 2 — training profile (P019). Shares the harness of the part 1 tests.
@MainActor
struct OnboardingTrainingTests {
    private typealias Base = OnboardingViewModelTests

    @Test func tenQuestionsInTotalAndProgressReachesTheEnd() async throws {
        #expect(OnboardingStep.questions == [
            .name, .birthDate, .sex, .body, .goal, .experience, .frequency, .equipment, .focus, .limitations,
        ])
        let env = try Base.harness()
        await env.walk(to: .limitations)
        #expect(env.model.progress == 1)
    }

    /// Every step has its place, exactly once; `units` lives on in old drafts only.
    @Test func theOrderHoldsEveryStep() {
        #expect(Set(OnboardingStep.order).count == OnboardingStep.order.count)
        #expect(Set(OnboardingStep.allCases).subtracting(OnboardingStep.order) == [.units])
    }

    @Test func aQuestionWithoutADefaultNeedsAnAnswer() async throws {
        let env = try Base.harness()
        await env.walk(to: .goal)
        #expect(!env.model.canAdvance)
        env.model.setGoal(.muscleGain)
        #expect(env.model.canAdvance)
        await env.model.advance()
        #expect(env.model.step == .experience)
        #expect(!env.model.canAdvance)
        env.model.setExperience(.twoToFiveYears)
        await env.model.advance()
        #expect(env.model.step == .frequency)
        #expect(env.model.canAdvance)  // three days are suggested
        await env.model.advance()
        #expect(env.model.step == .equipment)
        #expect(!env.model.canAdvance)
        env.model.setEquipment(.homeDumbbell)
        await env.model.advance()
        #expect(env.model.step == .focus)
        #expect(env.model.canAdvance)  // nothing in particular is an answer
        await env.model.advance()
        #expect(env.model.step == .limitations)
        #expect(env.model.canAdvance)  // "None" is the starting answer
    }

    /// The days are asked, the number follows from them.
    @Test func trainingDaysGiveTheFrequency() async throws {
        let env = try Base.harness()
        await env.walk(to: .frequency)
        #expect(env.model.trainingDays == TrainingWeek.suggested(3))
        env.model.setTrainingDay(1, true)  // Sunday
        #expect(env.model.trainingDays.last == 1, "the week starts on Monday")
        #expect(env.model.draft.weeklyFrequency == 4)
        for day in env.model.trainingDays { env.model.setTrainingDay(day, false) }
        #expect(!env.model.canAdvance, "a week without a day is no plan")
        env.model.setTrainingDay(3, true)
        #expect(env.model.canAdvance && env.model.draft.weeklyFrequency == 1)
    }

    @Test func threeFocusMusclesAtMost() throws {
        let env = try Base.harness()
        for muscle in ["chest", "glutes", "biceps"] { #expect(env.model.toggleFocus(muscle)) }
        #expect(!env.model.toggleFocus("lats"))
        #expect(env.model.focusMuscles == ["chest", "glutes", "biceps"])
        #expect(env.model.toggleFocus("glutes"), "one that is picked can always be taken out")
        #expect(env.model.toggleFocus("lats"))
        #expect(env.model.focusMuscles == ["chest", "biceps", "lats"])
    }

    @Test func noLimitationsExcludesAreasAndNote() throws {
        let env = try Base.harness()
        env.model.toggleLimitation(.knee)
        env.model.limitationNote = "old injury"
        env.model.toggleNoLimitations()
        #expect(env.model.draft.noLimitations)
        #expect(env.model.draft.limitations.isEmpty)
        #expect(env.model.limitationNote.isEmpty)
        env.model.toggleLimitation(.shoulder)  // picking an area clears "none"
        #expect(!env.model.draft.noLimitations)
        env.model.toggleLimitation(.shoulder)  // and toggles off again
        #expect(env.model.draft.limitations.isEmpty)
        #expect(env.model.draft.noLimitations, "nothing picked means none, never a dead end")
    }

    @Test func limitationNoteIsCapped() throws {
        let env = try Base.harness()
        env.model.limitationNote = String(repeating: "x", count: 500)
        #expect(env.model.limitationNote.count == LimitationCodec.noteLimit)
    }

    @Test func acceptingWritesTheTrainingProfileToTheStore() async throws {
        let env = try Base.harness()
        await env.walk(to: .contribution) { model in
            switch model.step {
            case .goal: model.setGoal(.fatLoss)
            case .experience: model.setExperience(.sixMonthsToTwoYears)
            case .frequency:
                model.setTrainingDay(3, true)
                model.setTrainingDay(5, true)
            case .equipment: model.setEquipment(.homeBarbell)
            case .focus: model.toggleFocus("chest")
            case .limitations:
                model.toggleLimitation(.lowerBack)
                model.toggleLimitation(.wrist)
                model.limitationNote = "  disc issue  "
            default: break
            }
        }
        let profile = try #require(try await env.profiles.profile(userId: env.userId)).input
        #expect(profile.experience == .sixMonthsToTwoYears)
        #expect(profile.goal == .fatLoss)
        #expect(profile.trainingDays == env.model.trainingDays)
        #expect(profile.weeklyFrequency == profile.trainingDays.count)
        #expect(Set(profile.trainingDays).isSuperset(of: [3, 5]))
        #expect(profile.focusMuscles == ["chest"])
        #expect(profile.equipmentAccess == .homeBarbell)
        let decoded = LimitationCodec.decode(profile.limitations)
        #expect(decoded.areas == [.lowerBack, .wrist])  // catalog order, not tap order
        #expect(decoded.note == "disc issue")
        #expect(try await env.measurements.all(userId: env.userId).count == 1)
    }

    @Test func leavingTheDefaultsSavesAnEvenWeekWithoutLimits() async throws {
        let env = try Base.harness()
        await env.walk(to: .contribution)
        let profile = try #require(try await env.profiles.profile(userId: env.userId)).input
        #expect(profile.limitations.isEmpty && profile.focusMuscles.isEmpty)
        #expect(profile.weeklyFrequency == 3 && profile.trainingDays == TrainingWeek.suggested(3))
    }

    @Test func resumesInTheMiddleOfTheTrainingQuestions() async throws {
        let userId = UUID()
        let defaults = UserDefaults(suiteName: "onboarding-resume2-\(UUID().uuidString)")!
        let first = try Base.harness(userId: userId, defaults: defaults)
        await first.walk(to: .focus) { model in
            if model.step == .frequency { model.setTrainingDay(1, true) }
        }
        first.model.toggleFocus("lats")
        await first.model.advance()

        let second = try Base.harness(userId: userId, defaults: defaults)
        #expect(second.model.step == .limitations)
        #expect(second.model.draft.experience == .twoToFiveYears)
        #expect(second.model.draft.goal == .strength)
        #expect(second.model.trainingDays.contains(1))
        #expect(second.model.focusMuscles == ["lats"])
        second.model.back()
        #expect(second.model.step == .focus)
    }

    // MARK: The end

    @Test func aGuestIsOfferedAProgramAndThenAnAccount() async throws {
        let env = try Base.harness(asksBestSets: true, offersProgram: true, offersAccount: true)
        await env.walk(to: .lifts)
        await env.model.skipLifts()
        #expect(env.model.step == .program, "without a set there is no score to reveal")
        env.model.leave(.account)
        #expect(env.model.step == .program, "only the page in front can be left")
        env.model.programWasCreated()
        env.model.leave(.program)
        #expect(env.model.step == .account)
        env.model.back()
        #expect(env.model.step == .program && env.model.hasProgram, "going back does not create it twice")
        env.model.leave(.program)
        env.model.leave(.account)
        #expect(env.model.isFinished)
    }

    @Test func anAccountHolderIsNotOfferedOne() async throws {
        let env = try Base.harness(offersProgram: true)
        await env.walk(to: .program)
        env.model.leave(.program)
        #expect(env.model.isFinished)
    }

    /// The guest signs in on the last page: the draft moves to the account and there is nothing left to ask.
    @Test func theDraftOfAGuestWhoGotAnAccountIsFinished() async throws {
        let userId = UUID()
        let defaults = UserDefaults(suiteName: "onboarding-linked-\(UUID().uuidString)")!
        let guest = try Base.harness(userId: userId, defaults: defaults, offersProgram: true, offersAccount: true)
        await guest.walk(to: .account)
        let owner = try Base.harness(userId: userId, defaults: defaults, offersProgram: true)
        #expect(owner.model.isFinished)
    }

    @Test func rulersRoundTripInBothUnits() {
        for scale in [BodyScale(system: .metric), BodyScale(system: .imperial)] {
            for tick in scale.heightTicks {
                #expect(scale.heightTick(cm: scale.heightCm(tick)) == tick)
                #expect(OnboardingRules.isValidHeight(cm: scale.heightCm(tick)))
            }
            for tick in scale.weightTicks {
                #expect(scale.weightTick(kg: scale.weightKg(tick)) == tick)
                #expect(OnboardingRules.isValidWeight(kg: scale.weightKg(tick)))
            }
        }
    }

    /// On the open iPhone Duo the ruler of the first set lay behind the button.
    @Test func questionAndAnswerStandSideBySideOnlyWhereTheWindowIsWideAndLow() {
        typealias Page = QuestionLayout<EmptyView, EmptyView>
        #expect(Page.isSplit(wide: true, height: 480))
        #expect(!Page.isSplit(wide: true, height: 900))
        #expect(!Page.isSplit(wide: false, height: 480))
    }

    @Test func limitationCodecRoundTripsAndIgnoresUnknownEntries() {
        let stored = LimitationCodec.encode([.hip, .shoulder], note: " careful ")
        #expect(stored == ["shoulder", "hip", "note:careful"])
        let decoded = LimitationCodec.decode(stored + ["future_area"])
        #expect(decoded.areas == [.shoulder, .hip])
        #expect(decoded.note == "careful")
        #expect(LimitationCodec.encode([], note: "  ").isEmpty)
    }
}
