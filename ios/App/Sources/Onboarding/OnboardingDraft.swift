import DataKit
import Foundation
import StrengthKit

/// The first setup, one question per step. Raw values are persisted in the draft, so they are never reused or
/// reordered; the order people see is `order`. `units` is only read from old drafts: the unit is chosen on the body
/// step now. (Raw values 5, 10 and 12 were interim "done" screens of earlier versions; such a draft resumes at the step
/// that took the number over, which is where that person has to go on.)
enum OnboardingStep: Int, CaseIterable, Codable, Sendable {
    case name, birthDate, sex, units, body
    case experience, goal, frequency, equipment, limitations
    /// Consent screens (P020): terms + privacy, then the optional model-contribution question.
    case terms, contribution
    /// First strength profile (P021): a set the person remembers, then the first score.
    case lifts, result
    /// Muscles to train more, on the body.
    case focus
    /// The week that follows from the answers, ready to be used.
    case program
    /// Keeping it all in an account; only for someone who has none.
    case account

    static let order: [OnboardingStep] = [
        .name, .birthDate, .sex, .body, .goal, .experience, .frequency, .equipment, .focus, .limitations,
        .terms, .contribution, .lifts, .result, .program, .account,
    ]

    /// Question steps only (the progress bar counts these).
    static let questions: [OnboardingStep] = Array(order.prefix { $0 != .terms })

    /// One tap answers these, and the answer turns the page.
    var isSingleChoice: Bool { [.sex, .goal, .experience, .equipment].contains(self) }
}

/// What the user has entered so far. Saved after every step so a killed app resumes where it stopped.
/// `birthDate` is never stored for an under-16 user (see `OnboardingViewModel`).
struct OnboardingDraft: Codable, Equatable, Sendable {
    var step: OnboardingStep = .name
    var firstName = ""
    var lastName = ""
    var birthDate: Date?
    var sex: Sex = .unspecified
    var unitSystem: UnitSystem = .metric
    var heightCm: Double = OnboardingRules.defaultHeightCm
    var weightKg: Double = OnboardingRules.defaultWeightKg
    // Part 2 (training profile). `nil` = not answered yet.
    var experience: Experience?
    var goal: Goal?
    var weeklyFrequency: Int = OnboardingRules.defaultWeeklyFrequency
    /// The weekdays picked (`Calendar` numbers); `weeklyFrequency` is their count. `nil` in drafts saved before the
    /// days themselves were asked.
    var trainingDays: [Int]?
    /// Muscles to train more, in the order picked. `nil` = the step has not been seen yet.
    var focusMuscles: [String]?
    var equipment: EquipmentAccess?
    var limitations: [BodyLimitation] = []
    /// "No limitations" was chosen explicitly (mutually exclusive with `limitations`).
    var noLimitations = false
    var limitationNote = ""
    // Part 3 (first strength profile). `nil` = the step has not been opened yet (also: drafts saved before P021).
    var lifts: [LiftEntry]?
    /// "I'd rather not say": an answer, unlike a question nobody has touched.
    var declinesSex: Bool?
    /// The program offered at the end was created: going back must not create it twice.
    var hasProgram: Bool?
}

extension OnboardingDraft {
    /// Whether the question of a step has its answer. Steps without one (or with a sensible default) always have it.
    func isAnswered(_ step: OnboardingStep) -> Bool {
        switch step {
        case .name: OnboardingRules.isValidFirstName(firstName)
        case .birthDate: birthDate != nil
        case .sex: sex != .unspecified || declinesSex == true
        case .goal: goal != nil
        case .experience: experience != nil
        case .equipment: equipment != nil
        default: true
        }
    }

    /// Where a saved draft goes on: at its step, or at the first question before it that is still open. Needed for drafts
    /// of versions that asked in another order.
    var resumeStep: OnboardingStep {
        let saved = step == .units ? .body : step
        guard let index = OnboardingStep.order.firstIndex(of: saved) else { return .name }
        return OnboardingStep.order[..<index].first { !isAnswered($0) } ?? saved
    }
}

/// Persistence for the draft, keyed by user so two accounts on one device never mix.
protocol OnboardingDraftStore: Sendable {
    func load(userId: UUID) -> OnboardingDraft?
    func save(_ draft: OnboardingDraft, userId: UUID)
    func clear(userId: UUID)
}

/// `UserDefaults` is documented as thread-safe, hence `@unchecked`.
struct UserDefaultsOnboardingDraftStore: OnboardingDraftStore {
    private let defaults: SendableDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = SendableDefaults(defaults) }

    private static let keyPrefix = "onboarding.draft."

    private func key(_ userId: UUID) -> String { Self.keyPrefix + userId.uuidString }

    func load(userId: UUID) -> OnboardingDraft? {
        guard let data = defaults.data(forKey: key(userId)) else { return nil }
        return try? JSONDecoder().decode(OnboardingDraft.self, from: data)
    }

    func save(_ draft: OnboardingDraft, userId: UUID) {
        guard let data = try? JSONEncoder().encode(draft) else { return }
        defaults.set(data, forKey: key(userId))
    }

    func clear(userId: UUID) { defaults.removeObject(forKey: key(userId)) }

    /// Removes every user's draft; used on sign-out so a name and birth date never outlive the session on the device.
    func clearAll() {
        for name in defaults.dictionaryRepresentation().keys where name.hasPrefix(Self.keyPrefix) {
            defaults.removeObject(forKey: name)
        }
    }
}
