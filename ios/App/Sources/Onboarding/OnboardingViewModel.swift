import DataKit
import Foundation
import Observation
import StrengthKit

/// Drives onboarding part 1 (identity and body data): validation, navigation, draft persistence, final save.
@MainActor
@Observable
final class OnboardingViewModel {
    private(set) var draft: OnboardingDraft
    /// True after an under-16 birth date: the "not yet" screen replaces the question.
    private(set) var isBlocked = false
    private(set) var isSaving = false
    private(set) var saveFailed = false
    /// Values read from Apple Health, waiting for the user's yes (P023). nil when nothing is pending.
    private(set) var healthSuggestion: HealthBodyProfile?
    /// The last Health lookup found nothing usable (denied, empty or unavailable); the screen says so quietly.
    private(set) var healthFoundNothing = false
    private(set) var isReadingHealth = false

    let userId: UUID
    private let store: any OnboardingDraftStore
    /// Answers given before sign-up; they start the draft and are cleared once the profile is saved.
    private let preSignup: any PreSignupStore
    private let profiles: any ProfileRepository
    private let measurements: any MeasurementRepository
    private let consents: ConsentService
    private let engine: any ScoreEngine
    private let health: any HealthService
    private let healthConnection: HealthConnection
    private let workouts: any WorkoutRepository
    /// Asks for a set to score after the consents; without it the flow goes straight to the (empty) result.
    private let asksBestSets: Bool
    private let now: () -> Date
    private let calendar: Calendar
    private let localeCode: String

    init(
        userId: UUID,
        store: any OnboardingDraftStore,
        preSignup: any PreSignupStore = UserDefaultsPreSignupStore(),
        profiles: any ProfileRepository,
        measurements: any MeasurementRepository,
        consents: ConsentService,
        engine: any ScoreEngine = ModelScoreEngine(),
        health: any HealthService = UnavailableHealthService(),
        healthConnection: HealthConnection = HealthConnection(),
        workouts: any WorkoutRepository,
        asksBestSets: Bool = false,
        deviceLocale: Locale = .current,
        localeCode: String = "en",
        now: @escaping () -> Date = { Date() },
        calendar: Calendar = .current
    ) {
        self.userId = userId
        self.store = store
        self.preSignup = preSignup
        self.profiles = profiles
        self.measurements = measurements
        self.consents = consents
        self.engine = engine
        self.health = health
        self.healthConnection = healthConnection
        self.workouts = workouts
        self.asksBestSets = asksBestSets
        self.localeCode = localeCode
        self.now = now
        self.calendar = calendar
        if let saved = store.load(userId: userId) {
            self.draft = saved
        } else if let seeded = preSignup.load()?.makeDraft() {
            // The questions were answered before the account existed: continue with the first one not asked yet.
            self.draft = seeded
        } else {
            var fresh = OnboardingDraft()
            fresh.unitSystem = .metric
            fresh.noLimitations = true  // "No limitations" is the starting answer; picking an area clears it.
            self.draft = fresh
        }
    }

    // MARK: Navigation

    var step: OnboardingStep { draft.step }

    /// Share of the five questions reached (the current one counts); full once part 1 is done.
    var progress: Double {
        guard let index = OnboardingStep.questions.firstIndex(of: draft.step) else { return 1 }
        return Double(index + 1) / Double(OnboardingStep.questions.count)
    }

    var canGoBack: Bool {
        isBlocked || (draft.step != .name && draft.step != .lifts)
    }

    var canAdvance: Bool {
        guard !isSaving else { return false }
        switch draft.step {
        case .name: return OnboardingRules.isValidFirstName(draft.firstName) && OnboardingRules.isValidLastName(draft.lastName)
        case .birthDate, .units: return true
        case .sex: return draft.sex != .unspecified
        case .body: return OnboardingRules.isValidHeight(cm: draft.heightCm) && OnboardingRules.isValidWeight(kg: draft.weightKg)
        case .experience: return draft.experience != nil
        case .goal: return !selectedGoals.isEmpty
        case .frequency: return OnboardingRules.weeklyFrequencyRange.contains(draft.weeklyFrequency)
        case .equipment: return draft.equipment != nil
        case .limitations: return draft.noLimitations || !draft.limitations.isEmpty
        // The consent screens have their own buttons (see `acceptLegal`, `decideContribution`).
        case .lifts: return true  // Every card may be skipped.
        case .terms, .contribution, .result: return false
        }
    }

    func back() {
        if isBlocked {
            isBlocked = false
            return
        }
        guard canGoBack, var previous = OnboardingStep(rawValue: draft.step.rawValue - 1) else { return }
        // Where the best set is not asked for, stepping back from the result must not land on it.
        if previous == .lifts, !asksBestSets { previous = .contribution }
        draft.step = previous
        persist()
    }

    /// Moves to the next question. On the last question this saves the profile; await it before reading `step`.
    func advance() async {
        guard canAdvance else { return }
        switch draft.step {
        case .name:
            draft.firstName = OnboardingRules.trimmed(draft.firstName)
            draft.lastName = OnboardingRules.trimmed(draft.lastName)
            go(to: .birthDate)
        case .birthDate:
            confirmBirthDate()
        case .body:
            await save()
        case .sex, .units, .experience, .goal, .frequency, .equipment:
            // Plain questions: the next step is the next case (the enum order is persisted, so it is stable).
            if let next = OnboardingStep(rawValue: draft.step.rawValue + 1) { go(to: next) }
        case .limitations: await save()
        case .lifts: await saveLifts()
        case .terms, .contribution, .result: break
        }
    }

    // MARK: Consents (P020)

    /// "Kabul ediyorum ve devam et": stores terms + privacy with their versions, then asks about contribution.
    func acceptLegal() async {
        guard draft.step == .terms, !isSaving else { return }
        await run { [consents, userId] in try await consents.acceptLegal(userId: userId) }
        if !saveFailed { go(to: .contribution) }
    }

    /// Answers "Modeli birlikte geliştirelim". Both answers are stored; only the explicit button grants.
    func decideContribution(_ granted: Bool) async {
        guard draft.step == .contribution, !isSaving else { return }
        await run { [consents, userId] in try await consents.setContribution(granted, userId: userId) }
        if !saveFailed { go(to: asksBestSets ? .lifts : .result) }
    }

    private func run(_ work: () async throws -> Void) async {
        isSaving = true
        saveFailed = false
        defer { isSaving = false }
        do {
            try await work()
        } catch {
            Log.app.error("Onboarding consent save failed: \(error)")
            saveFailed = true
        }
    }

    // MARK: Name

    var firstName: String {
        get { draft.firstName }
        set { draft.firstName = newValue }
    }

    var lastName: String {
        get { draft.lastName }
        set { draft.lastName = newValue }
    }

    // MARK: Birth date

    /// The date shown by the wheel: the chosen one, or the starting point.
    var birthDateForDisplay: Date { draft.birthDate ?? OnboardingRules.defaultBirthDate(now: now(), calendar: calendar) }

    var birthDateRange: ClosedRange<Date> {
        let today = now()
        let oldest = calendar.date(byAdding: .year, value: -(OnboardingRules.maximumAge + 1), to: today) ?? today
        return oldest...today
    }

    func setBirthDate(_ date: Date) { draft.birthDate = date }

    var birthDateCheck: OnboardingRules.BirthDateCheck {
        OnboardingRules.checkBirthDate(birthDateForDisplay, now: now(), calendar: calendar)
    }

    private func confirmBirthDate() {
        switch birthDateCheck {
        case .valid:
            draft.birthDate = birthDateForDisplay
            go(to: .sex)
        case .tooYoung:
            // Under 16: nothing about this person is kept — not even the name typed so far.
            draft.birthDate = nil
            store.clear(userId: userId)
            isBlocked = true
        case .implausible:
            break  // The wheel is range-limited; kept as a guard.
        }
    }

    // MARK: Other answers

    /// Picking a sex also moves height and weight to that sex's starting point, unless the user already changed them.
    func setSex(_ sex: Sex) {
        draft.sex = sex
        let starts: [(Double, Double)] = [(170, 70), (180, 80)]
        guard starts.contains(where: { $0.0 == draft.heightCm && $0.1 == draft.weightKg }) else { return }
        switch sex {
        case .male: draft.heightCm = 180; draft.weightKg = 80
        case .female: draft.heightCm = 170; draft.weightKg = 70
        case .unspecified: break
        }
    }

    func setUnitSystem(_ system: UnitSystem) { draft.unitSystem = system }

    func setHeight(cm: Double) { draft.heightCm = cm }

    func setWeight(kg: Double) { draft.weightKg = kg }

    // MARK: Apple Health (P023)

    var isHealthAvailable: Bool { health.isAvailable }

    /// "Fill in from Apple Health": asks for permission (only now), reads what Health has and proposes it.
    /// Nothing changes until `applyHealthSuggestion()`.
    func requestHealthSuggestion() async {
        guard health.isAvailable, !isReadingHealth else { return }
        isReadingHealth = true
        healthFoundNothing = false
        defer { isReadingHealth = false }
        _ = await health.requestAuthorization()
        // Seeing the sheet connects Health: weigh-ins entered there are imported once the profile exists.
        healthConnection.markConnected(userId: userId)
        let suggestion = OnboardingHealthRules.sanitized(await health.bodyProfile(), now: now(), calendar: calendar)
        healthSuggestion = suggestion.isEmpty ? nil : suggestion
        healthFoundNothing = suggestion.isEmpty
    }

    /// The user said yes: copy the proposed values into the draft (birth date and sex are only touched when Health has them).
    func applyHealthSuggestion() {
        guard let suggestion = healthSuggestion else { return }
        if let height = suggestion.heightCm { draft.heightCm = height }
        if let weight = suggestion.weightKg { draft.weightKg = weight }
        if let birthDate = suggestion.birthDate { draft.birthDate = birthDate }
        if let sex = suggestion.sex { draft.sex = sex }
        healthSuggestion = nil
        persist()
    }

    func dismissHealthSuggestion() { healthSuggestion = nil }

    // MARK: Training profile (part 2)

    func setExperience(_ value: Experience) { draft.experience = value }

    /// Goals in the order picked; the first one is the primary goal that is stored on the profile.
    var selectedGoals: [Goal] { draft.goals ?? draft.goal.map { [$0] } ?? [] }

    func setGoal(_ value: Goal) {
        draft.goals = [value]
        draft.goal = value
    }

    /// Several goals may be picked; at least one stays selected for the flow to continue.
    func toggleGoal(_ value: Goal) {
        var goals = selectedGoals
        if let index = goals.firstIndex(of: value) { goals.remove(at: index) } else { goals.append(value) }
        draft.goals = goals
        draft.goal = goals.first
    }

    func setWeeklyFrequency(_ days: Int) {
        draft.weeklyFrequency = Swift.min(Swift.max(days, OnboardingRules.weeklyFrequencyRange.lowerBound),
                                          OnboardingRules.weeklyFrequencyRange.upperBound)
    }

    func setEquipment(_ value: EquipmentAccess) { draft.equipment = value }

    /// Toggles one body area; picking an area clears "no limitations".
    func toggleLimitation(_ area: BodyLimitation) {
        draft.noLimitations = false
        if let index = draft.limitations.firstIndex(of: area) {
            draft.limitations.remove(at: index)
        } else {
            draft.limitations.append(area)
        }
    }

    /// "No limitations" is exclusive: it clears the areas and the note.
    func toggleNoLimitations() {
        draft.noLimitations.toggle()
        if draft.noLimitations {
            draft.limitations = []
            draft.limitationNote = ""
        }
    }

    var limitationNote: String {
        get { draft.limitationNote }
        set {
            draft.limitationNote = String(newValue.prefix(OnboardingRules.limitationNoteLimit))
            if !draft.limitationNote.isEmpty { draft.noLimitations = false }
        }
    }

    // MARK: First strength profile (part 3)

    var weightUnit: WeightUnit { draft.unitSystem == .metric ? .kilograms : .pounds }

    var liftImplement: LiftImplement { OnboardingLifts.implement(for: draft.equipment) }

    var liftEntries: [LiftEntry] { draft.lifts ?? OnboardingLifts.blank() }

    func entry(for lift: BasicLift) -> LiftEntry {
        liftEntries.first { $0.lift == lift } ?? LiftEntry(lift: lift)
    }

    /// `value` is in the user's unit; `nil` or a non-positive number clears the weight.
    func setLiftWeight(_ lift: BasicLift, value: Double?) {
        update(lift) { entry in
            guard let value, value.isFinite, value > 0 else { return entry.weightKg = nil }
            entry.weightKg = Swift.min(weightUnit.kilograms(from: value), OnboardingLifts.maximumWeightKg)
        }
    }

    func setLiftReps(_ lift: BasicLift, reps: Int) {
        update(lift) { $0.reps = Swift.min(Swift.max(reps, OnboardingLifts.repsRange.lowerBound), OnboardingLifts.repsRange.upperBound) }
    }

    func setLiftSkipped(_ lift: BasicLift, _ skipped: Bool) {
        update(lift) { $0.skipped = skipped }
    }

    /// The ruler may still be rolling when the score is asked for: what counts is the weight it showed then, or the page
    /// after it would score another weight than the one that was stored.
    private func update(_ lift: BasicLift, _ change: (inout LiftEntry) -> Void) {
        guard !isSaving, draft.step != .result else { return }
        var entries = liftEntries
        guard let index = entries.firstIndex(where: { $0.lift == lift }) else { return }
        change(&entries[index])
        draft.lifts = entries
        persist()
    }

    /// Sets the score can be computed from, in card order.
    var reportedSets: [LiftSet] {
        let implement = liftImplement
        return liftEntries.compactMap { entry in
            guard entry.isComplete, let weight = entry.weightKg, let reps = entry.reps else { return nil }
            return LiftSet(lift: entry.lift, implement: implement, weightKg: weight, reps: reps)
        }
    }

    /// One score per reported lift; empty when every card was skipped.
    var results: [LiftResult] {
        let athlete = athlete
        return reportedSets.compactMap { set in
            engine.estimate(set, for: athlete).map { LiftResult(lift: $0.lift, score: $0.score) }
        }
    }

    /// The Strength Score of all reported lifts together: what Today shows afterwards.
    var overallScore: Double? { engine.overall(reportedSets, for: athlete) }

    private var athlete: AthleteProfile {
        AthleteProfile(
            sex: scoreSex, bodyweightKg: draft.weightKg,
            ageYears: draft.birthDate.map { OnboardingRules.age(birthDate: $0, now: now(), calendar: calendar) } ?? 30
        )
    }

    private var scoreSex: ScoreSex {
        switch draft.sex {
        case .male: .male
        case .female: .female
        case .unspecified: .unspecified
        }
    }

    /// Stores the reported sets as one finished workout (replacing an earlier one if the user came back).
    private func saveLifts() async {
        let draft = OnboardingWorkout.draft(from: reportedSets, at: now())
        await run { [workouts, userId] in try await workouts.replaceOnboardingWorkout(draft, userId: userId) }
        if !saveFailed { go(to: .result) }
    }

    /// "I don't know yet": nothing is stored, whatever the ruler showed, and there is no score to reveal.
    func skipLifts() async {
        guard draft.step == .lifts, !isSaving else { return }
        draft.lifts = nil
        await saveLifts()
    }

    /// Onboarding is over: the resume draft is no longer needed.
    func finish() { store.clear(userId: userId) }

    // MARK: Saving

    private func save() async {
        guard let birthDate = draft.birthDate else { return go(to: .birthDate) }
        isSaving = true
        saveFailed = false
        defer { isSaving = false }
        let input = ProfileInput(
            firstName: draft.firstName.isEmpty ? nil : draft.firstName,
            lastName: draft.lastName.isEmpty ? nil : draft.lastName,
            birthDate: birthDate,
            sex: draft.sex,
            heightCm: draft.heightCm,
            unitSystem: draft.unitSystem,
            locale: localeCode
        )
        do {
            // Part 1 (saved after the body step) must not wipe training answers already on file, and the
            // final save writes the whole profile at once.
            var merged = input
            if let old = try await profiles.profile(userId: userId)?.input {
                merged.experience = old.experience
                merged.goal = old.goal
                merged.weeklyFrequency = old.weeklyFrequency
                merged.equipmentAccess = old.equipmentAccess
                merged.limitations = old.limitations
            }
            if draft.step == .limitations {
                merged.experience = draft.experience ?? merged.experience
                merged.goal = draft.goal ?? merged.goal
                merged.weeklyFrequency = draft.weeklyFrequency
                merged.equipmentAccess = draft.equipment ?? merged.equipmentAccess
                merged.limitations = LimitationCodec.encode(draft.limitations, note: draft.limitationNote)
            }
            try await profiles.upsert(merged, userId: userId)
            if draft.step == .body {
                try await saveWeight()
                go(to: .experience)
            } else {
                // Answers given before sign-up skip the body step, so the weight is saved here instead.
                var next = OnboardingStep.terms
                if let answers = preSignup.load(), answers.isComplete {
                    try await saveWeight()
                    // Terms accepted in the quiz are recorded now that there is an account.
                    if answers.acceptedLegal {
                        try await consents.acceptLegal(userId: userId)
                        next = .contribution
                        if let granted = answers.contribution {
                            try await consents.setContribution(granted, userId: userId)
                            next = asksBestSets ? .lifts : .result
                        }
                    }
                    preSignup.clear()
                }
                go(to: next)
            }
        } catch {
            Log.app.error("Onboarding save failed: \(error)")
            saveFailed = true
        }
    }

    /// One measurement for today: a retry updates it instead of adding a duplicate.
    private func saveWeight() async throws {
        let today = now()
        let input = MeasurementInput(date: today, weightKg: draft.weightKg, source: .manual)
        if let latest = try await measurements.latest(userId: userId),
           latest.input.source == .manual, calendar.isDate(latest.input.date, inSameDayAs: today) {
            // Keep any tape measurements already taken that day.
            var kept = input
            kept.circumferences = latest.input.circumferences
            try await measurements.update(id: latest.id, with: kept)
        } else {
            try await measurements.add(input, userId: userId)
        }
    }

    // MARK: Helpers

    private func go(to step: OnboardingStep) {
        draft.step = step
        persist()
    }

    /// Writes the draft. Never called while an under-16 date is pending.
    private func persist() {
        store.save(draft, userId: userId)
    }
}
