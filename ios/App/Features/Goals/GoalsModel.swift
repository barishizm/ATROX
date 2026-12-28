import DataKit
import DesignSystem
import Foundation
import Observation
import StrengthKit

/// The user's lift goals with where each lift stands today and, for Pro, when the target comes within reach.
@MainActor
@Observable
final class GoalsModel {
    struct Lift: Identifiable, Equatable {
        let id: String
        let name: String
        /// The estimated max; for a lift that carries the body, only what is added to it.
        let currentKg: Double
        /// The body's part of the estimate; 0 for everything on a bar.
        var bodyShareKg = 0.0
        var isAdded: Bool { bodyShareKg > 0 }
    }

    struct Row: Identifiable, Equatable {
        let goal: LiftGoal
        let name: String
        let currentKg: Double
        /// Weight on top of the body.
        var isAdded = false
        var outlook: GoalOutlook
        var id: String { goal.id }
        var fraction: Double { goal.reachedAt == nil ? goal.fraction(at: currentKg) : 1 }
    }

    let store: LiftGoalStore
    let unit: WeightUnit
    let locale: Locale
    /// Lifts with an estimate, best scored first: only they can carry a goal.
    private(set) var lifts: [Lift] = []
    private(set) var rows: [Row] = []
    private(set) var isLoaded = false

    @ObservationIgnored private let context: HistoryContext
    @ObservationIgnored private let center: ScoreCenter

    init(store: LiftGoalStore, context: HistoryContext, center: ScoreCenter) {
        self.store = store
        self.context = context
        self.center = center
        unit = context.unit
        locale = context.locale
    }

    var overview: ScoreOverview? { center.overview }
    func isScored(_ exerciseId: String) -> Bool { lifts.contains { $0.id == ScoreCalculator.scoringId(exerciseId) } }

    func load() async {
        let names = await context.loadNames()
        let scored = center.overview?.exercises ?? [:]
        let shares = await center.service.bodyweightShares(userId: context.userId)
        lifts = scored.compactMap { id, value -> (Lift, Double)? in
            guard let estimate = value.strength.e1rmKg else { return nil }
            // Set in added weight: a heavier body alone must not reach a pull-up goal.
            let share = shares[id] ?? 0
            guard estimate > share else { return nil }
            return (Lift(id: id, name: names[id] ?? id, currentKg: estimate - share, bodyShareKg: share), value.score.score)
        }
            .sorted { ($0.1, $1.0.id) > ($1.1, $0.0.id) }.map(\.0)
        if !lifts.isEmpty { store.settle(estimates: Dictionary(uniqueKeysWithValues: lifts.map { ($0.id, $0.currentKg) })) }
        await refreshRows(names: names)
        isLoaded = true
    }

    private func refreshRows(names: [String: String]) async {
        var made: [Row] = []
        for goal in store.goals where goal.reachedAt.map({ $0 > .now.addingTimeInterval(-Self.celebratedFor) }) ?? true {
            let lift = lifts.first { $0.id == goal.exerciseId }
            // A lift not trained for long has no estimate any more: the goal stays, at its start.
            let current = lift?.currentKg ?? goal.startKg
            var outlook = GoalOutlook.reached
            if goal.reachedAt == nil {
                let progress = await center.service.exerciseProgress(
                    userId: context.userId, exerciseId: goal.exerciseId, population: center.overview?.population ?? .gym
                )
                let share = lift?.bodyShareKg ?? 0
                outlook = GoalOutlook.make(target: goal.targetKg + share, current: current + share, progress: progress)
            }
            made.append(Row(goal: goal, name: names[goal.exerciseId] ?? goal.exerciseId, currentKg: current, isAdded: lift?.isAdded ?? false, outlook: outlook))
        }
        rows = made
    }

    /// A reached goal stands on Today for two weeks, then makes room.
    private static let celebratedFor: TimeInterval = 14 * 86_400

    func set(_ exerciseId: String, targetKg: Double) async {
        guard let lift = lifts.first(where: { $0.id == exerciseId }) else { return }
        store.set(exerciseId: exerciseId, targetKg: targetKg, currentKg: lift.currentKg)
        await load()
    }

    func remove(_ exerciseId: String) async {
        store.remove(exerciseId)
        Haptics.play(HapticMoment.removed)
        await load()
    }

    /// The estimated one-rep max each level begins at, lightest first.
    func levels(_ exerciseId: String) async -> [(level: ScoreLevel, kg: Double)] {
        let insight = await center.service.insight(
            userId: context.userId, exerciseId: exerciseId, population: center.overview?.population ?? .gym
        )
        let share = lifts.first { $0.id == exerciseId }?.bodyShareKg ?? 0
        return (insight?.distribution?.levels ?? []).compactMap { marker in
            ScoreLevel.allCases.first { $0.localizationKey.hasSuffix(".\(marker.key)") }.map { ($0, marker.e1rmKg - share) }
        }
        .sorted { $0.1 < $1.1 }
    }

    /// "100 kg", or "+20 kg" for weight on top of the body.
    func weightText(_ kg: Double, isAdded: Bool = false) -> String {
        (isAdded ? "+" : "") + WeightFormat.string(kilograms: kg, unit: unit, locale: locale)
    }

    /// The next round number that is at least a twentieth away: 85.7 → 90, 97 → 110.
    static func suggestion(currentKg: Double, unit: WeightUnit) -> Double {
        let step = unit == .kilograms ? 10.0 : 20.0
        return unit.kilograms(from: ((unit.value(fromKilograms: currentKg) * 1.05) / step).rounded(.up) * step)
    }
}

extension AppContainer {
    func goalStore(for userId: UUID) -> LiftGoalStore {
        if let existing = goalStores[userId] { return existing }
        let store = LiftGoalStore(userId: userId, defaults: .device)
        goalStores[userId] = store
        return store
    }

    func makeGoalsModel() async -> GoalsModel? {
        guard let context = await makeHistoryContext(), let center = await scoreCenter() else { return nil }
        let model = GoalsModel(store: goalStore(for: context.userId), context: context, center: center)
        await model.load()
        return model
    }
}
