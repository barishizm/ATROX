import DataKit
import Foundation
import Testing

@testable import ATROX

@MainActor
struct OnboardingViewModelTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    /// 2026-06-15 12:00 UTC.
    static let today = Date(timeIntervalSince1970: 1_781_524_800)

    static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    struct Harness {
        let model: OnboardingViewModel
        let store: UserDefaultsOnboardingDraftStore
        let profiles: SwiftDataProfileRepository
        let measurements: SwiftDataMeasurementRepository
        let consentRepository: SwiftDataConsentRepository
        let workouts: SwiftDataWorkoutRepository
        let userId: UUID

        /// Answers every question up to `step` (which stays open) the way a person would; `change` gets a word in before a
        /// step is left.
        @MainActor
        func walk(to step: OnboardingStep, change: (OnboardingViewModel) -> Void = { _ in }) async {
            for _ in OnboardingStep.allCases where model.step != step {
                switch model.step {
                case .name: model.firstName = "Ada"
                case .birthDate: model.setBirthDate(OnboardingViewModelTests.date(1995, 3, 2))
                case .sex: model.setSex(.male)
                case .goal: model.setGoal(.strength)
                case .experience: model.setExperience(.twoToFiveYears)
                case .equipment: model.setEquipment(.fullGym)
                default: break
                }
                change(model)
                switch model.step {
                case .terms: await model.acceptLegal()
                case .contribution: await model.decideContribution(false)
                case .result, .program, .account: model.leave(model.step)
                default: await model.advance()
                }
            }
        }
    }

    static func harness(
        userId: UUID = UUID(), defaults: UserDefaults? = nil, locale: Locale = Locale(identifier: "tr_TR"),
        health: any HealthService = UnavailableHealthService(), asksBestSets: Bool = false,
        offersProgram: Bool = false, offersAccount: Bool = false
    ) throws -> Harness {
        let defaults = defaults ?? UserDefaults(suiteName: "onboarding-tests-\(UUID().uuidString)")!
        let container = try DataStore.inMemory()
        let store = UserDefaultsOnboardingDraftStore(defaults: defaults)
        let profiles = SwiftDataProfileRepository(modelContainer: container)
        let measurements = SwiftDataMeasurementRepository(modelContainer: container)
        let consentRepository = SwiftDataConsentRepository(modelContainer: container)
        let workouts = SwiftDataWorkoutRepository(modelContainer: container)
        let model = OnboardingViewModel(
            userId: userId, store: store, profiles: profiles, measurements: measurements,
            consents: ConsentService(repository: consentRepository), health: health,
            workouts: workouts, asksBestSets: asksBestSets, offersProgram: offersProgram, offersAccount: offersAccount,
            deviceLocale: locale, localeCode: "tr", now: { today }, calendar: calendar
        )
        return Harness(
            model: model, store: store, profiles: profiles, measurements: measurements,
            consentRepository: consentRepository,
            workouts: workouts, userId: userId
        )
    }

    /// The second touch of a double tap must not answer the next page, down to accepting the terms.
    @Test func aDoubleTapTurnsOnePageOnly() async throws {
        let model = try Self.harness().model
        model.doubleTap = .seconds(60)
        model.firstName = "Ada"
        let first = model.step
        await model.advance()
        let second = model.step
        #expect(second != first)
        #expect(model.canAdvance || second == .birthDate)
        model.setBirthDate(OnboardingViewModelTests.date(1995, 3, 2))
        await model.advance()
        #expect(model.step == second, "still the same touch")
        model.doubleTap = .zero
        await model.advance()
        #expect(model.step != second)
    }

    // MARK: Rules

    @Test func ageBoundaryIsSixteenYears() {
        let cal = Self.calendar
        let now = Self.today
        #expect(OnboardingRules.checkBirthDate(Self.date(2010, 6, 15), now: now, calendar: cal) == .valid)
        #expect(OnboardingRules.checkBirthDate(Self.date(2010, 6, 16), now: now, calendar: cal) == .tooYoung)
        #expect(OnboardingRules.checkBirthDate(Self.date(2011, 6, 15), now: now, calendar: cal) == .tooYoung)  // 15
        #expect(OnboardingRules.checkBirthDate(Self.date(2027, 1, 1), now: now, calendar: cal) == .implausible)
        #expect(OnboardingRules.checkBirthDate(Self.date(1900, 1, 1), now: now, calendar: cal) == .implausible)
    }

    @Test func namesAreTrimmedAndLimited() {
        #expect(!OnboardingRules.isValidFirstName("   "))
        #expect(OnboardingRules.isValidFirstName("  Ada "))
        #expect(!OnboardingRules.isValidFirstName(String(repeating: "a", count: 51)))
        #expect(OnboardingRules.isValidLastName(""))
    }

    @Test func unitDefaultFollowsRegion() {
        #expect(OnboardingRules.defaultUnitSystem(for: Locale(identifier: "en_US")) == .imperial)
        #expect(OnboardingRules.defaultUnitSystem(for: Locale(identifier: "tr_TR")) == .metric)
        #expect(OnboardingRules.defaultUnitSystem(for: Locale(identifier: "en_GB")) == .metric)
    }

    // MARK: Navigation

    @Test func startsOnNameAndNeedsAFirstName() throws {
        let env = try Self.harness()
        #expect(env.model.step == .name)
        #expect(!env.model.canGoBack)
        #expect(!env.model.canAdvance)
        env.model.firstName = "Ada"
        #expect(env.model.canAdvance)
    }

    @Test func walksThroughAllStepsAndBack() async throws {
        let env = try Self.harness()
        env.model.firstName = " Ada "
        await env.model.advance()
        #expect(env.model.step == .birthDate)
        #expect(env.model.draft.firstName == "Ada")
        env.model.setBirthDate(Self.date(1995, 3, 2))
        await env.model.advance()
        #expect(env.model.step == .sex)
        #expect(!env.model.canAdvance)
        env.model.setSex(.male)
        await env.model.advance()
        #expect(env.model.step == .body, "the unit is chosen there, not on a page of its own")
        #expect(env.model.isMovingForward)
        env.model.back()
        #expect(env.model.step == .sex)
        #expect(env.model.canGoBack && !env.model.isMovingForward)
        #expect(env.model.canAdvance, "the answer is still there")
    }

    @Test func progressGrowsAcrossQuestions() async throws {
        let env = try Self.harness()
        let first = env.model.progress
        env.model.firstName = "Ada"
        await env.model.advance()
        #expect(env.model.progress > first)
        #expect(first > 0 && env.model.progress < 1)
    }

    /// The wheel is handed its date on every redraw: within a day it has to be the same one.
    @Test func theDateWheelStartsOnAWholeDay() {
        let morning = Self.date(2026, 6, 15), evening = morning.addingTimeInterval(6 * 3600)
        let first = OnboardingRules.defaultBirthDate(now: morning, calendar: Self.calendar)
        #expect(first == OnboardingRules.defaultBirthDate(now: evening, calendar: Self.calendar))
        #expect(OnboardingRules.age(birthDate: first, now: evening, calendar: Self.calendar) == 25)
    }

    // MARK: Under 16

    @Test func underSixteenIsBlockedAndNothingIsKept() async throws {
        let env = try Self.harness()
        env.model.firstName = "Kid"
        await env.model.advance()
        env.model.setBirthDate(Self.date(2012, 1, 1))  // 14
        await env.model.advance()
        #expect(env.model.isBlocked)
        #expect(env.model.step == .birthDate)
        #expect(env.model.draft.birthDate == nil)
        #expect(env.store.load(userId: env.userId) == nil)
        #expect(try await env.profiles.profile(userId: env.userId) == nil)
        #expect(try await env.measurements.latest(userId: env.userId) == nil)
    }

    @Test func blockedScreenGoesBackToTheDateAndAllowsACorrection() async throws {
        let env = try Self.harness()
        env.model.firstName = "Ada"
        await env.model.advance()
        env.model.setBirthDate(Self.date(2012, 1, 1))
        await env.model.advance()
        env.model.back()
        #expect(!env.model.isBlocked)
        #expect(env.model.step == .birthDate)
        env.model.setBirthDate(Self.date(2002, 1, 1))
        await env.model.advance()
        #expect(env.model.step == .sex)
        #expect(env.model.draft.birthDate == Self.date(2002, 1, 1))
    }

    // MARK: Body, units

    @Test func heightAndWeightBoundsAreEnforced() async throws {
        let env = try Self.harness()
        await env.walk(to: .body)
        env.model.setHeight(cm: 99)
        #expect(!env.model.canAdvance)
        env.model.setHeight(cm: 180)
        env.model.setWeight(kg: 301)
        #expect(!env.model.canAdvance)
        env.model.setWeight(kg: 82.5)
        #expect(env.model.canAdvance)
    }

    /// The unit is not a question of its own: it starts with the region's, one touch on the body page changes it.
    @Test func unitSystemStartsWithTheDeviceRegion() throws {
        #expect(try Self.harness(locale: Locale(identifier: "en_US")).model.draft.unitSystem == .imperial)
        #expect(try Self.harness(locale: Locale(identifier: "tr_TR")).model.draft.unitSystem == .metric)
    }

    // MARK: Saving

    /// Nothing personal is written before the terms are accepted; afterwards everything is there, in metric storage.
    @Test func answersAreSavedWithTheConsentAndNotBefore() async throws {
        let env = try Self.harness()
        await env.walk(to: .terms) { model in
            switch model.step {
            case .sex: model.setSex(.female)
            case .body:
                // 5′10″ and 150 lb, entered in imperial, are stored as cm / kg.
                model.setUnitSystem(.imperial)
                model.setHeight(cm: LengthFormat.centimeters(feet: 5, inches: 10))
                model.setWeight(kg: WeightUnit.pounds.kilograms(from: 150))
            default: break
            }
        }
        #expect(try await env.profiles.profile(userId: env.userId) == nil)
        #expect(try await env.measurements.latest(userId: env.userId) == nil)

        await env.model.acceptLegal()
        #expect(env.model.step == .contribution)
        let profile = try #require(try await env.profiles.profile(userId: env.userId)).input
        #expect(profile.firstName == "Ada")
        #expect(profile.lastName == nil)
        #expect(profile.sex == .female)
        #expect(profile.unitSystem == .imperial)
        #expect(profile.locale == "tr")
        #expect(abs(profile.heightCm - 177.8) < 0.01)
        #expect(profile.birthDate == Self.date(1995, 3, 2))
        let weight = try #require(try await env.measurements.latest(userId: env.userId)).input
        #expect(abs(weight.weightKg - 68.04) < 0.01)
        #expect(weight.source == .manual)
    }

    /// Going back, changing an answer and accepting again: the profile follows, the weigh-in of the day stays one.
    @Test func aChangedAnswerIsSavedAgainWithoutASecondMeasurement() async throws {
        let env = try Self.harness()
        await env.walk(to: .contribution)
        while env.model.step != .body { env.model.back() }
        env.model.setWeight(kg: 91)
        await env.walk(to: .contribution)
        let all = try await env.measurements.all(userId: env.userId)
        #expect(all.count == 1 && all[0].input.weightKg == 91)
    }

    /// The surname is no longer asked; one that is already in the profile is not lost.
    @Test func anExistingLastNameIsKept() async throws {
        let env = try Self.harness()
        await env.walk(to: .contribution)
        var profile = try #require(try await env.profiles.profile(userId: env.userId)).input
        profile.lastName = "Lovelace"
        try await env.profiles.upsert(profile, userId: env.userId)
        env.model.back()
        await env.model.acceptLegal()
        #expect(try await env.profiles.profile(userId: env.userId)?.input.lastName == "Lovelace")
    }

    /// Not wanting to say it is an answer, and Apple Health does not overrule it.
    @Test func theSexCanBeLeftOpen() async throws {
        let env = try Self.harness()
        await env.walk(to: .sex)
        #expect(!env.model.canAdvance, "an untouched question has no answer")
        env.model.setSex(.unspecified)
        #expect(env.model.canAdvance)
        await env.model.advance()
        #expect(env.model.step == .body)
    }

    // MARK: Resume

    @Test func resumesFromTheSavedDraft() async throws {
        let userId = UUID()
        let defaults = UserDefaults(suiteName: "onboarding-resume-\(UUID().uuidString)")!
        let first = try Self.harness(userId: userId, defaults: defaults)
        first.model.firstName = "Ada"
        await first.model.advance()
        first.model.setBirthDate(Self.date(1995, 3, 2))
        await first.model.advance()
        first.model.setSex(.male)
        await first.model.advance()
        #expect(first.model.step == .body)

        // "App killed": a new model over the same stored draft.
        let second = try Self.harness(userId: userId, defaults: defaults)
        #expect(second.model.step == .body)
        #expect(second.model.draft.firstName == "Ada")
        #expect(second.model.draft.birthDate == Self.date(1995, 3, 2))
        #expect(second.model.draft.sex == .male)
        #expect(second.model.canGoBack)
    }

    @Test func draftsOfDifferentUsersDoNotMix() async throws {
        let defaults = UserDefaults(suiteName: "onboarding-users-\(UUID().uuidString)")!
        let adaEnv = try Self.harness(defaults: defaults)
        adaEnv.model.firstName = "Ada"
        await adaEnv.model.advance()
        let otherEnv = try Self.harness(defaults: defaults)
        #expect(otherEnv.model.step == .name)
        #expect(otherEnv.model.draft.firstName.isEmpty)
    }

    // MARK: Drafts of earlier versions

    /// Versions before this one asked the experience before the goal and had a page for the unit.
    @Test func anOldDraftResumesAtTheFirstOpenQuestion() {
        var draft = OnboardingDraft()
        draft.firstName = "Ada"
        draft.birthDate = Self.date(1995, 3, 2)
        draft.sex = .male
        draft.step = .units
        #expect(draft.resumeStep == .body)
        draft.step = .experience
        #expect(draft.resumeStep == .goal, "the goal comes first now")
        draft.goal = .strength
        #expect(draft.resumeStep == .experience)
        draft.step = .terms
        #expect(draft.resumeStep == .experience, "a skipped question is asked before the consents")
    }

    @Test func aDraftWithoutTheNewFieldsStillLoads() throws {
        let userId = UUID()
        let defaults = UserDefaults(suiteName: "onboarding-old-\(UUID().uuidString)")!
        var draft = OnboardingDraft()
        draft.firstName = "Ada"
        draft.weeklyFrequency = 4
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(draft)) as? [String: Any])
        for key in ["trainingDays", "focusMuscles", "hasProgram", "declinesSex"] { json.removeValue(forKey: key) }
        json["goals"] = ["strength", "fat_loss"]
        defaults.set(try JSONSerialization.data(withJSONObject: json), forKey: "onboarding.draft.\(userId.uuidString)")
        let model = try Self.harness(userId: userId, defaults: defaults).model
        #expect(model.firstName == "Ada")
        #expect(model.trainingDays.count == 4 && model.focusMuscles.isEmpty && !model.hasProgram)
    }
}
