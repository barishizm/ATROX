import DataKit
import DesignSystem
import Foundation
import Observation
import StrengthKit

/// State of the overall score card (P067) and of the widgets (P096): the overall strength score, the next workout,
/// the weekly goal and the streak.
@MainActor
@Observable
final class TodayModel {
    struct PlannedDay: Equatable {
        let routineId: UUID
        let dayId: UUID
        let routineName: String
        let dayName: String
        let exerciseCount: Int
        let exercises: [ExerciseRef]

        init(_ day: RoutineDaySnapshot, of routine: RoutineSnapshot) {
            routineId = routine.id
            dayId = day.id
            routineName = routine.name
            dayName = day.name
            exerciseCount = day.exercises.count
            exercises = day.exercises.map(\.ref)
        }
    }

    struct Suggestion: Equatable {
        let templateId: String
        let name: String
        let daysPerWeek: Int
        let minutes: Int
    }

    enum Plan: Equatable {
        case planned(PlannedDay)
        /// No active program: the template that fits the profile best.
        case suggestion(Suggestion)
        case none
    }

    private(set) var isLoading = true
    private(set) var status: DashboardStatus = .noData
    private(set) var overall: GroupScore?
    /// Reference group the overall score was computed against (shown on the share card).
    private(set) var population: ReferencePopulation = .gym
    private(set) var facts: DashboardFacts?
    private(set) var plan: Plan = .none
    /// Every day of the active program (P096: the choices of the "Start workout" shortcut).
    private(set) var programDays: [PlannedDay] = []
    /// What the weekly plan puts on each weekday (1 = Sunday); empty without one.
    private(set) var plannedWeek: [Int: PlannedDay] = [:]
    private(set) var unavailable: ScoreUnavailable?
    /// The exercise that would cover a missing pattern of a provisional score.
    private(set) var hintName: String?
    /// Exercise id → name in the app language (the Workout tab's day preview).
    private(set) var names: [String: String] = [:]
    /// Day numbers (`ScoreCalculator.dayNumber`) with at least one finished workout (the week strip).
    private(set) var trainedDays: Set<Int> = []

    /// Working sets of the last eight Monday-to-Sunday weeks, oldest first; empty until they were read.
    private(set) var weeklySets: [Int] = []

    /// Which muscles still rest, and what every exercise trains.
    private(set) var recovery: RecoveryReport = .empty
    @ObservationIgnored private var roles: [String: MuscleRoles] = [:]

    private static let weeksOfSets = 8

    let context: HistoryContext
    @ObservationIgnored private let center: ScoreCenter
    @ObservationIgnored private let stats: TrainingStats
    let planStore: RoutinePlanStore
    @ObservationIgnored private let profile: ProfileInput?
    @ObservationIgnored private let calendar: Calendar
    /// Keeps the stored insights fresh: the weekly summary and the coach's get_insights read them without refreshing.
    @ObservationIgnored private let insights: InsightService?
    /// Hands the overall score to the social layer (P087); the server drops it while sharing is off.
    @ObservationIgnored private let publishScore: (@Sendable (ScorePublication) async -> Bool)?
    @ObservationIgnored private var lastPublished: ScorePublication?

    init(
        context: HistoryContext, center: ScoreCenter, stats: TrainingStats, plan: RoutinePlanStore, profile: ProfileInput?,
        insights: InsightService? = nil, calendar: Calendar = .current,
        publishScore: (@Sendable (ScorePublication) async -> Bool)? = nil
    ) {
        self.publishScore = publishScore
        self.context = context
        self.center = center
        self.stats = stats
        planStore = plan
        self.profile = profile
        self.insights = insights
        self.calendar = calendar
    }

    /// `whenShown` runs once everything on screen is known, before the work nobody waits for.
    func load(whenShown: () -> Void = {}) async {
        let names = await context.loadNames()
        self.names = names
        trainedDays = Set(await stats.workoutCalendar(userId: context.userId).keys)
        let overview = center.overview
        overall = overview?.overall
        population = overview?.population ?? .gym
        unavailable = overview == nil ? center.unavailable : nil
        status = DashboardStatus.make(overall: overview?.overall, allPatterns: overview?.allPatterns ?? [])
        if case .provisional(let missing) = status, let pattern = PatternSuggestion.first(missing: missing),
           let id = PatternSuggestion.exerciseId(for: pattern) {
            hintName = names[id]
        } else {
            hintName = nil
        }
        let planned = planStore.dayByWeekday.count
        let loaded = await stats.dashboard(
            userId: context.userId, population: overview?.population ?? .gym, overallScore: overview?.overall?.score,
            goal: planned > 0 ? planned : nil
        )
        // Before the page shows: the note on the day's muscles would otherwise push the list down a moment later.
        if roles.isEmpty { roles = await stats.muscleRoles() }
        recovery = await stats.recovery(userId: context.userId)
        facts = loaded
        plan = await resolvePlan()
        isLoading = false
        whenShown()
        // After the card is shown: nothing on screen waits for it. The widgets need none of it.
        guard let insights else { return }
        if loaded.finishedWorkouts > 0 { weeklySets = await stats.calendarWeekSets(userId: context.userId, weeks: Self.weeksOfSets) }
        _ = await insights.refresh(userId: context.userId)
        await publishOverall(weekly: loaded.workoutsThisWeek)
    }

    /// Whether the muscles of a day are ready, for the note under it.
    func recovery(for day: RoutineDaySnapshot, in routines: [RoutineSnapshot], now: Date = Date()) -> DayRecovery? {
        DayRecovery.make(for: day, in: routines, report: recovery, roles: roles, now: now)
    }

    /// What went well lately, for the summary on the Workout page.
    var highlights: [TodayHighlight] {
        facts.map { TodayHighlight.make(facts: $0, names: names, unit: context.unit, locale: context.locale) } ?? []
    }

    /// Sends the overall score once per change; the server decides whether the user shares it and whether it is plausible.
    private func publishOverall(weekly: Int) async {
        guard let publishScore, let overall else { return }
        let publication = ScorePublication(
            score: min(max(Int(overall.score.rounded()), 1), 99), isProvisional: overall.provisional,
            weeklyWorkouts: min(max(weekly, 0), 50)
        )
        guard publication != lastPublished else { return }
        // Remembered only once the server took it, so a rejected or failed publish is tried again on the next load.
        if await publishScore(publication) { lastPublished = publication }
    }

    /// The newest overall score. It is worked out a moment after a change is saved, so the page reloads for it as well.
    var latestScore: Double? { center.overview?.overall?.score }

    /// Changes with the active program and the weekly plan, so the view can reload when either is edited.
    var planSignature: String {
        let week = planStore.dayByWeekday.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value.uuidString)" }.joined(separator: ",")
        return (planStore.activeRoutineId?.uuidString ?? "-") + "|" + week
    }

    private func resolvePlan() async -> Plan {
        let routines = (try? await context.routines.all(userId: context.userId)) ?? []
        programDays = []
        // Templates are split into one program per day, so the next day may belong to any program, not just the active one.
        func planned(_ dayId: UUID?) -> Plan? {
            guard let dayId, let routine = routines.first(where: { $0.days.contains { $0.id == dayId } }),
                  let day = routine.days.first(where: { $0.id == dayId }), !day.exercises.isEmpty else { return nil }
            programDays = routine.days.map { PlannedDay($0, of: routine) }
            return .planned(PlannedDay(day, of: routine))
        }
        let known = Set(routines.flatMap(\.days).map(\.id))
        let week = planStore.dayByWeekday.filter { known.contains($0.value) }
        plannedWeek = week.compactMapValues { id in
            routines.lazy.compactMap { routine in routine.days.first { $0.id == id && !$0.exercises.isEmpty }.map { PlannedDay($0, of: routine) } }.first
        }
        let weekday = calendar.component(.weekday, from: Date())
        if let plan = planned(NextWorkout.planned(week, weekday: weekday, trainedToday: facts?.trainedToday == true)) { return plan }
        let active = routines.first { $0.id == planStore.activeRoutineId }
        func next(in routine: RoutineSnapshot) async -> Plan? {
            let last = await stats.lastRoutineDayId(userId: context.userId, routineId: routine.id)
            return planned(NextWorkout.pick(routine: routine, weekdayPlan: [:], weekday: weekday, lastDayId: last)?.id)
        }
        let last = await stats.lastDayId(userId: context.userId)
        if let plan = planned(NextWorkout.following(last, in: routines)) { return plan }
        if let active, let plan = await next(in: active) { return plan }
        if let profile, let library = try? TemplateLibrary.bundled(),
           let best = TemplateRecommender.recommend(library.templates, for: TemplateProfile(profile), count: 1).first {
            return .suggestion(Suggestion(
                templateId: best.template.id, name: best.template.name.resolve(languageCode: context.languageCode),
                daysPerWeek: best.template.daysPerWeek, minutes: best.template.estimatedMinutes
            ))
        }
        return .none
    }
}
