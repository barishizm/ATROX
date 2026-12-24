import DataKit
import Foundation
import Observation
import StrengthKit

/// Drives the first setup: validation, navigation, a draft that survives an app kill, and the save. Nothing personal is
/// written to the profile before the terms are accepted; until then the answers are only in the draft on this device.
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
    private let profiles: any ProfileRepository
    private let measurements: any MeasurementRepository
    private let consents: ConsentService
    private let engine: any ScoreEngine
    private let health: any HealthService
    private let healthConnection: HealthConnection
    private let workouts: any WorkoutRepository
    /// Asks for a set to score after the consents; without it the flow goes straight to the (empty) result.
    private let asksBestSets: Bool
    /// Ends with a program made from the answers.
    private let offersProgram: Bool
    /// Someone without an account is offered one at the end.
    private let offersAccount: Bool
    /// The last step was left: the app opens.
    private(set) var isFinished = false
    /// The last turn of a page went to the next one, not back; the page comes in from that side.
    private(set) var isMovingForward = true
    /// How long after a page came up a touch still belongs to the last one. Zero for tests, which do not wait.
    @ObservationIgnored var doubleTap: Duration
    @ObservationIgnored private var arrivedAt: ContinuousClock.Instant?
    private let now: () -> Date
    private let calendar: Calendar
    private let localeCode: String

    init(
        userId: UUID,
        store: any OnboardingDraftStore,
        profiles: any ProfileRepository,
        measurements: any MeasurementRepository,
        consents: ConsentService,
        engine: any ScoreEngine = ModelScoreEngine(),
        health: any HealthService = UnavailableHealthService(),
        healthConnection: HealthConnection = HealthConnection(),
        workouts: any WorkoutRepository,
        asksBestSets: Bool = false,
        offersProgram: Bool = false,
        offersAccount: Bool = false,
        doubleTap: Duration = .zero,
        deviceLocale: Locale = .current,
        localeCode: String = "en",
        now: @escaping () -> Date = { Date() },
        calendar: Calendar = .current
    ) {
        self.userId = userId
        self.store = store
        self.profiles = profiles
        self.measurements = measurements
        self.consents = consents
        self.engine = engine
        self.health = health
        self.healthConnection = healthConnection
        self.workouts = workouts
        self.asksBestSets = asksBestSets
        self.offersProgram = offersProgram
        self.offersAccount = offersAccount
        self.doubleTap = doubleTap
        self.localeCode = localeCode
        self.now = now
        self.calendar = calendar
        if let saved = store.load(userId: userId) {
            self.draft = saved
            self.draft.step = saved.resumeStep
        } else {
            var fresh = OnboardingDraft()
            fresh.unitSystem = OnboardingRules.defaultUnitSystem(for: deviceLocale)
            fresh.trainingDays = TrainingWeek.suggested(OnboardingRules.defaultWeeklyFrequency)
            fresh.noLimitations = true  // "No limitations" is the starting answer; picking an area clears it.
            self.draft = fresh
        }
        // A page this run does not have: a result without a score, or the offer of an account to a guest who comes back as
        // the owner of one. It goes on with the next page, or into the app.
        if !steps.contains(draft.step) { goOn() }
    }

    // MARK: Navigation

    var step: OnboardingStep { draft.step }

    /// The steps of this run, in order.
    var steps: [OnboardingStep] {
        OnboardingStep.order.filter { step in
            switch step {
            case .lifts: asksBestSets
            case .result: asksBestSets && !results.isEmpty  // Without a set there is no score to reveal.
            case .program: offersProgram
            case .account: offersAccount
            default: true
            }
        }
    }

    /// Share of the questions reached (the current one counts); full once they are done.
    var progress: Double {
        guard let index = OnboardingStep.questions.firstIndex(of: draft.step) else { return 1 }
        return Double(index + 1) / Double(OnboardingStep.questions.count)
    }

    var canGoBack: Bool { isBlocked || draft.step != steps.first }

    var canAdvance: Bool {
        guard !isSaving else { return false }
        switch draft.step {
        case .name: return OnboardingRules.isValidFirstName(draft.firstName)
        case .body: return OnboardingRules.isValidHeight(cm: draft.heightCm) && OnboardingRules.isValidWeight(kg: draft.weightKg)
        case .frequency: return OnboardingRules.weeklyFrequencyRange.contains(trainingDays.count)
        case .limitations: return draft.noLimitations || !draft.limitations.isEmpty || !draft.limitationNote.isEmpty
        case .birthDate, .units, .focus, .lifts: return true
        case .sex, .goal, .experience, .equipment: return draft.isAnswered(draft.step)
        // These have their own buttons (`acceptLegal`, `decideContribution`, `leave`).
        case .terms, .contribution, .result, .program, .account: return false
        }
    }

    /// The page's button stands where the last page's did: the second touch of a double tap would answer a question nobody
    /// has read, down to accepting the terms.
    private var hasJustArrived: Bool { arrivedAt.map { ContinuousClock.now - $0 < doubleTap } ?? false }

    func back() {
        if isBlocked {
            isBlocked = false
            return
        }
        guard !isSaving, let index = steps.firstIndex(of: draft.step), index > 0 else { return }
        isMovingForward = false
        // Turned to and left again: under 16 the date is not kept either.
        if draft.step == .birthDate, birthDateCheck == .tooYoung { draft.birthDate = nil }
        draft.step = steps[index - 1]
        persist()
    }

    /// Answers the current step and moves on; await it before reading `step`.
    func advance() async {
        guard canAdvance, !hasJustArrived else { return }
        switch draft.step {
        case .name:
            draft.firstName = OnboardingRules.trimmed(draft.firstName)
            goOn()
        case .birthDate: confirmBirthDate()
        case .focus:
            draft.focusMuscles = focusMuscles
            goOn()
        case .lifts: await saveLifts()
        default: goOn()
        }
    }

    /// Leaves a page at the end that has buttons of its own (the score, the program, the account).
    func leave(_ step: OnboardingStep) {
        guard draft.step == step, [.result, .program, .account].contains(step), !hasJustArrived else { return }
        goOn()
    }

    /// To the next step of this run, or out.
    private func goOn() {
        guard let index = OnboardingStep.order.firstIndex(of: draft.step) else { return }
        isMovingForward = true
        let steps = steps
        guard let next = OnboardingStep.order[(index + 1)...].first(where: steps.contains) else { return isFinished = true }
        go(to: next)
    }

    // MARK: Consents (P020)

    /// "Kabul ediyorum ve devam et": stores terms + privacy with their versions, and only then the answers so far.
    func acceptLegal() async {
        guard draft.step == .terms, !isSaving, !hasJustArrived else { return }
        guard draft.birthDate != nil else { return go(to: .birthDate) }
        await run { [consents, userId] in
            try await consents.acceptLegal(userId: userId)
            try await saveProfile()
            try await saveWeight()
        }
        if !saveFailed { goOn() }
    }

    /// Answers "Modeli birlikte geliştirelim". Both answers are stored; only the explicit button grants.
    func decideContribution(_ granted: Bool) async {
        guard draft.step == .contribution, !isSaving, !hasJustArrived else { return }
        await run { [consents, userId] in try await consents.setContribution(granted, userId: userId) }
        if !saveFailed { goOn() }
    }

    private func run(_ work: () async throws -> Void) async {
        isSaving = true
        saveFailed = false
        defer { isSaving = false }
        do {
            try await work()
        } catch {
            Log.app.error("Onboarding save failed: \(error)")
            saveFailed = true
        }
    }

    // MARK: Name

    var firstName: String {
        get { draft.firstName }
        set { draft.firstName = newValue }
    }

    // MARK: Birth date

    /// The age that goes with the wheel, shown while it turns.
    var ageForDisplay: Int { OnboardingRules.age(birthDate: birthDateForDisplay, now: now(), calendar: calendar) }

    /// The date shown by the wheel: the chosen one, or the starting point.
    var birthDateForDisplay: Date { draft.birthDate ?? OnboardingRules.defaultBirthDate(now: now(), calendar: calendar) }

    /// Whole days, like the starting point: the same range all day.
    var birthDateRange: ClosedRange<Date> {
        let today = calendar.startOfDay(for: now())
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
            goOn()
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
        draft.declinesSex = sex == .unspecified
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
        // "I'd rather not say" is an answer, too: Health does not overrule it.
        if let sex = suggestion.sex, draft.declinesSex != true { draft.sex = sex }
        healthSuggestion = nil
        persist()
    }

    func dismissHealthSuggestion() { healthSuggestion = nil }

    // MARK: Training profile (part 2)

    func setExperience(_ value: Experience) { draft.experience = value }

    func setGoal(_ value: Goal) { draft.goal = value }

    /// The training weekdays, Monday first.
    var trainingDays: [Int] { TrainingWeek.sorted(draft.trainingDays ?? TrainingWeek.suggested(draft.weeklyFrequency)) }

    func setTrainingDay(_ weekday: Int, _ on: Bool) {
        var days = Set(trainingDays)
        if on { days.insert(weekday) } else { days.remove(weekday) }
        draft.trainingDays = TrainingWeek.sorted(days)
        draft.weeklyFrequency = max(1, days.count)
    }

    // MARK: Focus

    var focusMuscles: [String] { draft.focusMuscles ?? [] }

    /// Adds or removes a muscle; `false` when three are picked already.
    @discardableResult
    func toggleFocus(_ muscle: String) -> Bool {
        var muscles = focusMuscles
        if let index = muscles.firstIndex(of: muscle) {
            muscles.remove(at: index)
        } else {
            guard muscles.count < FocusRules.maximumMuscles else { return false }
            muscles.append(muscle)
        }
        draft.focusMuscles = muscles
        return true
    }

    // MARK: Program

    var hasProgram: Bool { draft.hasProgram ?? false }

    func programWasCreated() {
        draft.hasProgram = true
        persist()
    }

    // MARK: Equipment and limitations

    /// A weight told for the barbell is not one for a dumbbell: with other equipment the first set is asked again.
    func setEquipment(_ value: EquipmentAccess) {
        let implement = liftImplement
        draft.equipment = value
        if liftImplement != implement { draft.lifts = nil }
    }

    /// Toggles one body area; picking an area clears "no limitations".
    func toggleLimitation(_ area: BodyLimitation) {
        draft.noLimitations = false
        if let index = draft.limitations.firstIndex(of: area) {
            draft.limitations.remove(at: index)
        } else {
            draft.limitations.append(area)
        }
        if draft.limitations.isEmpty, draft.limitationNote.isEmpty { draft.noLimitations = true }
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
            draft.noLimitations = draft.limitationNote.isEmpty && draft.limitations.isEmpty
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
        if !saveFailed { goOn() }
    }

    /// "I don't know yet": nothing is stored, whatever the ruler showed, and there is no score to reveal.
    func skipLifts() async {
        guard draft.step == .lifts, !isSaving, !hasJustArrived else { return }
        draft.lifts = nil
        await saveLifts()
    }

    /// Onboarding is over: the resume draft is no longer needed.
    func finish() { store.clear(userId: userId) }

    // MARK: Saving

    private func saveProfile() async throws {
        guard let birthDate = draft.birthDate else { return }
        let old = try await profiles.profile(userId: userId)?.input
        let input = ProfileInput(
            firstName: draft.firstName.isEmpty ? nil : draft.firstName,
            // Asked in an earlier version, and still possible in "Edit profile".
            lastName: draft.lastName.isEmpty ? old?.lastName : draft.lastName,
            birthDate: birthDate, sex: draft.sex, heightCm: draft.heightCm, unitSystem: draft.unitSystem,
            experience: draft.experience ?? old?.experience ?? .noExperience, goal: draft.goal ?? old?.goal ?? .generalHealth,
            weeklyFrequency: trainingDays.count, equipmentAccess: draft.equipment ?? old?.equipmentAccess ?? .fullGym,
            limitations: LimitationCodec.encode(draft.limitations, note: draft.limitationNote), locale: localeCode,
            focusMuscles: focusMuscles, trainingDays: trainingDays
        )
        try await profiles.upsert(input, userId: userId)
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

    #if DEBUG
    /// A run that starts behind the consents (`-debug-open onboarding/program`) still needs the rows they would have written.
    func saveForDebugging() async {
        try? await saveProfile()
        try? await saveWeight()
    }
    #endif

    // MARK: Helpers

    private func go(to step: OnboardingStep) {
        draft.step = step
        arrivedAt = .now
        persist()
    }

    /// Writes the draft. Never called while an under-16 date is pending.
    private func persist() {
        store.save(draft, userId: userId)
    }
}
