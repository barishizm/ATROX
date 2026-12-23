import DataKit
import Foundation
import Observation

/// Form state for "Edit profile": every onboarding answer except the unit system (that lives in Settings).
@MainActor
@Observable
final class ProfileEditModel {
    var firstName: String
    var lastName: String
    var birthDate: Date
    var sex: Sex
    var heightCm: Double
    var experience: Experience
    var goal: Goal
    /// The weekdays, Monday first. Someone who only ever gave a number sees a spread of that many, and keeps the number until
    /// they touch a day.
    private(set) var trainingDays: [Int]
    private(set) var focusMuscles: [String]
    var equipment: EquipmentAccess
    var limitations: [BodyLimitation]
    var limitationNote: String

    let unitSystem: UnitSystem
    private let base: ProfileInput
    private let now: () -> Date
    private let calendar: Calendar

    init(profile: ProfileInput, now: @escaping () -> Date = { Date() }, calendar: Calendar = .current) {
        base = profile
        self.now = now
        self.calendar = calendar
        unitSystem = profile.unitSystem
        firstName = profile.firstName ?? ""
        lastName = profile.lastName ?? ""
        birthDate = profile.birthDate
        sex = profile.sex
        heightCm = profile.heightCm
        experience = profile.experience
        goal = profile.goal
        trainingDays = profile.trainingDays.isEmpty ? TrainingWeek.suggested(profile.weeklyFrequency) : TrainingWeek.sorted(profile.trainingDays)
        focusMuscles = profile.focusMuscles
        equipment = profile.equipmentAccess
        let decoded = LimitationCodec.decode(profile.limitations)
        limitations = decoded.areas
        limitationNote = decoded.note
    }

    var birthDateRange: ClosedRange<Date> {
        let today = now()
        let oldest = calendar.date(byAdding: .year, value: -(OnboardingRules.maximumAge + 1), to: today) ?? today
        return oldest...today
    }

    var birthDateCheck: OnboardingRules.BirthDateCheck {
        OnboardingRules.checkBirthDate(birthDate, now: now(), calendar: calendar)
    }

    var canSave: Bool {
        OnboardingRules.isValidFirstName(firstName) && OnboardingRules.isValidLastName(lastName)
            && birthDateCheck == .valid && OnboardingRules.isValidHeight(cm: heightCm)
            && OnboardingRules.weeklyFrequencyRange.contains(trainingDays.count)
    }

    var hasChanges: Bool { input() != base }

    func toggle(_ area: BodyLimitation) {
        if let index = limitations.firstIndex(of: area) {
            limitations.remove(at: index)
        } else {
            limitations.append(area)
        }
    }

    func setTrainingDay(_ weekday: Int, _ on: Bool) {
        var days = Set(trainingDays)
        if on { days.insert(weekday) } else { days.remove(weekday) }
        trainingDays = TrainingWeek.sorted(days)
    }

    /// Adds or removes a muscle; `false` when there is no room for another.
    func toggleFocus(_ muscle: String) -> Bool {
        if let index = focusMuscles.firstIndex(of: muscle) {
            focusMuscles.remove(at: index)
        } else {
            guard focusMuscles.count < FocusRules.maximumMuscles else { return false }
            focusMuscles.append(muscle)
        }
        return true
    }

    func setNote(_ text: String) { limitationNote = String(text.prefix(OnboardingRules.limitationNoteLimit)) }

    /// The profile as edited; fields this form does not own (units, locale) are carried over.
    func input() -> ProfileInput {
        var result = base
        let first = OnboardingRules.trimmed(firstName)
        let last = OnboardingRules.trimmed(lastName)
        result.firstName = first.isEmpty ? nil : first
        result.lastName = last.isEmpty ? nil : last
        result.birthDate = birthDate
        result.sex = sex
        result.heightCm = heightCm
        result.experience = experience
        result.goal = goal
        result.focusMuscles = focusMuscles
        if !base.trainingDays.isEmpty || trainingDays != TrainingWeek.suggested(base.weeklyFrequency) {
            result.trainingDays = trainingDays
            result.weeklyFrequency = trainingDays.count
        }
        result.equipmentAccess = equipment
        result.limitations = LimitationCodec.encode(limitations, note: limitationNote)
        return result
    }
}
