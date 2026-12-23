import DataKit
import Foundation
import Observation

/// Setting the daily target: one question the app cannot know (how somebody spends the day), then a page where the whole
/// calculation can be moved by hand. What was answered survives closing the page.
@MainActor
@Observable
final class NutritionPlanModel {
    enum Step: Equatable { case weight, movement, plan }

    /// What is kept on the device until the plan is used.
    struct Draft: Codable, Equatable {
        var everyday: ActivityLevel?
        var stop: Int?
        var goalWeightKg: Double?
        /// The goal of the profile it was made for.
        var goal: Goal?

        private static func key(_ userId: UUID) -> String { "nutrition.plan.draft.\(userId.uuidString)" }

        static func load(userId: UUID, defaults: UserDefaults) -> Draft? {
            defaults.data(forKey: key(userId)).flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
        }

        func save(userId: UUID, defaults: UserDefaults) {
            defaults.set(try? JSONEncoder().encode(self), forKey: Self.key(userId))
        }

        static func clear(userId: UUID, defaults: UserDefaults) { defaults.removeObject(forKey: key(userId)) }
    }

    let profile: NutritionProfile
    let scale: BodyScale
    private let userId: UUID
    private let defaults: UserDefaults
    private(set) var steps: [Step]
    private(set) var step: Step
    private(set) var isMovingForward = true
    private(set) var weightKg: Double
    private(set) var everyday: ActivityLevel?
    private(set) var stop: Int
    /// The goal weight per direction, so swinging the dial over and back does not lose what was set.
    private var goals: [WeightDirection: Double] = [:]
    /// Where the way to a goal weight began, for a plan that is running already.
    private let begun: (direction: WeightDirection, weightKg: Double)?
    /// The goal weight is reached: the page opens on keeping it, and says why.
    let hasReachedGoal: Bool
    /// What the weekly look back found out. It corrects the answer about everyday life it was measured with, no other.
    private var learnedFrom: EnergyPlanner.Input?
    private(set) var isSaving = false
    private(set) var failed = false

    init(profile: NutritionProfile, record: TargetRecord?, userId: UUID, defaults: UserDefaults = .device) {
        self.profile = profile
        self.userId = userId
        self.defaults = defaults
        scale = BodyScale(system: profile.weightUnit == .pounds ? .imperial : .metric)
        weightKg = profile.weightKg ?? 70
        // How somebody spends the day is true for every goal; the dial of an unfinished page only for the one it was for.
        let draft = Draft.load(userId: userId, defaults: defaults).map { $0.goal == profile.goal ? $0 : Draft(everyday: $0.everyday) }
        learnedFrom = record?.basis.input
        let answered = draft?.everyday ?? record?.basis.input.everyday
        everyday = answered
        let suggested = WeightPlan(direction: WeightDirection(goal: profile.goal))
        // A plan made for another goal is only half an answer: the dial opens where the new goal points.
        let hasNewGoal = record?.basis.goal.map { $0 != profile.goal } ?? false
        hasReachedGoal = !hasNewGoal && record?.hasReachedGoal == true
        let wanted = hasNewGoal ? suggested : hasReachedGoal ? WeightPlan(direction: .maintain) : record?.plan ?? suggested
        let stop = draft?.stop ?? wanted.stop
        self.stop = stop
        begun = record.map { ($0.plan.direction, $0.startWeightKg) }
        var steps: [Step] = []
        if profile.weightKg == nil { steps.append(.weight) }
        // Answered before: the page with the numbers opens at once, and the answer can be changed there.
        if answered == nil { steps.append(.movement) }
        self.steps = steps + [.plan]
        step = steps.first ?? .plan
        if !hasReachedGoal, let plan = record?.plan, let goal = plan.goalWeightKg { goals[plan.direction] = goal }
        if let goal = draft?.goalWeightKg, let stop = draft?.stop { goals[WeightPlan(stop: stop).direction] = goal }
        self.stop = min(max(stop, stops.lowerBound), stops.upperBound)
    }

    // MARK: The calculation

    var input: EnergyPlanner.Input {
        var input = profile.input(weightKg: weightKg, everyday: everyday ?? .sedentary)
        if let learnedFrom, learnedFrom.everyday == input.everyday { input.learned = input.learned(from: learnedFrom) }
        return input
    }

    /// Losing weight is not on the dial for someone under 18 or already light.
    var stops: ClosedRange<Int> { EnergyPlanner.allowsLoss(input) ? -3...3 : 0...3 }

    var wanted: WeightPlan {
        var plan = WeightPlan(stop: stop)
        guard plan.direction != .maintain else { return plan }
        plan.goalWeightKg = goals[plan.direction] ?? EnergyPlanner.suggestedGoalWeight(for: input, direction: plan.direction)
        // What the ruler shows is what is used: a goal set before the last weigh-in may lie behind the person by now.
        if let goal = plan.goalWeightKg, let ticks = goalTicks {
            plan.goalWeightKg = min(max(goal, scale.weightKg(ticks.lowerBound)), scale.weightKg(ticks.upperBound))
        }
        return plan
    }

    var plan: EnergyPlan { EnergyPlanner.plan(for: input, wanting: wanted) }
    var weeksToGoal: ClosedRange<Int>? { EnergyPlanner.weeksToGoal(for: input, wanting: wanted) }

    /// The goal weights that make sense for the direction: down to a healthy weight, or up from today's.
    var goalTicks: ClosedRange<Int>? {
        let now = scale.weightTick(kg: weightKg)
        switch WeightPlan(stop: stop).direction {
        case .maintain: return nil
        case .lose:
            let lowest = scale.weightTick(kg: EnergyPlanner.lowestGoalWeight(heightCm: profile.heightCm))
            // Rounding to whole pounds may land below the healthy weight.
            let least = scale.weightKg(lowest) + 0.01 < EnergyPlanner.lowestGoalWeight(heightCm: profile.heightCm) ? lowest + 1 : lowest
            return least < now ? least...(now - 1) : nil
        case .gain: return (now + 1)...min(now + 60, scale.weightTicks.upperBound + 60)
        }
    }

    var goalTick: Int {
        guard let ticks = goalTicks else { return 0 }
        return min(max(scale.weightTick(kg: wanted.goalWeightKg ?? weightKg), ticks.lowerBound), ticks.upperBound)
    }

    /// The weight at the start and how far (0…1) today's is from there to the goal; nil before anything has moved.
    var journey: (startKg: Double, share: Double)? {
        guard let begun, begun.direction == wanted.direction, let goal = wanted.goalWeightKg, abs(begun.weightKg - weightKg) >= 0.1,
              abs(goal - begun.weightKg) >= 0.1 else { return nil }
        return (begun.weightKg, min(max((weightKg - begun.weightKg) / (goal - begun.weightKg), 0), 1))
    }

    // MARK: Answers

    func setWeight(tick: Int) { weightKg = scale.weightKg(tick) }

    func setEveryday(_ level: ActivityLevel) {
        everyday = level
        keep()
    }

    func forgetLearned() { learnedFrom = nil }

    func setStop(_ new: Int) {
        stop = min(max(new, stops.lowerBound), stops.upperBound)
        keep()
    }

    func setGoal(tick: Int) {
        guard wanted.direction != .maintain else { return }
        goals[wanted.direction] = scale.weightKg(tick)
        keep()
    }

    private func keep() {
        Draft(everyday: everyday, stop: stop, goalWeightKg: goals[WeightPlan(stop: stop).direction], goal: profile.goal)
            .save(userId: userId, defaults: defaults)
    }

    // MARK: Pages

    var canGoBack: Bool { steps.first != step }

    func next() {
        guard let index = steps.firstIndex(of: step), index + 1 < steps.count else { return }
        isMovingForward = true
        step = steps[index + 1]
        // The weight may have changed what can be offered.
        stop = min(max(stop, stops.lowerBound), stops.upperBound)
    }

    func back() {
        guard let index = steps.firstIndex(of: step), index > 0 else { return }
        isMovingForward = false
        step = steps[index - 1]
    }

    /// A weight answered here is a weigh-in like any other, whichever way the page is left.
    func keepWeight(on model: NutritionModel) async {
        guard profile.weightKg == nil, model.weights.isEmpty else { return }
        _ = await model.logWeight(kg: weightKg)
    }

    func use(on model: NutritionModel) async -> Bool {
        guard !isSaving else { return false }
        isSaving = true
        failed = false
        defer { isSaving = false }
        await keepWeight(on: model)
        guard await model.use(wanted, input: input) else {
            failed = true
            return false
        }
        Draft.clear(userId: userId, defaults: defaults)
        return true
    }
}
