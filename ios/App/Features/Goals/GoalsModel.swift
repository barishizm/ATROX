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
        let currentKg: Double
    }

    struct Row: Identifiable, Equatable {
        let goal: LiftGoal
        let name: String
        let currentKg: Double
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
        lifts = scored.compactMap { id, value in value.strength.e1rmKg.map { (Lift(id: id, name: names[id] ?? id, currentKg: $0), value.score.score) } }
            .sorted { ($0.1, $1.0.id) > ($1.1, $0.0.id) }.map(\.0)
        if !lifts.isEmpty { store.settle(estimates: Dictionary(uniqueKeysWithValues: lifts.map { ($0.id, $0.currentKg) })) }
        await refreshRows(names: names)
        isLoaded = true
    }

    private func refreshRows(names: [String: String]) async {
        var made: [Row] = []
        for goal in store.goals {
            // A lift not trained for long has no estimate any more: the goal stays, at its start.
            let current = lifts.first { $0.id == goal.exerciseId }?.currentKg ?? goal.startKg
            var outlook = GoalOutlook.reached
            if goal.reachedAt == nil {
                let progress = await center.service.exerciseProgress(
                    userId: context.userId, exerciseId: goal.exerciseId, population: center.overview?.population ?? .gym
                )
                outlook = GoalOutlook.make(target: goal.targetKg, current: current, progress: progress)
            }
            made.append(Row(goal: goal, name: names[goal.exerciseId] ?? goal.exerciseId, currentKg: current, outlook: outlook))
        }
        rows = made
    }

    func set(_ exerciseId: String, targetKg: Double) async {
        guard let lift = lifts.first(where: { $0.id == exerciseId }) else { return }
        store.set(exerciseId: exerciseId, targetKg: targetKg, currentKg: lift.currentKg)
        await load()
    }

    func remove(_ exerciseId: String) async {
        store.remove(exerciseId)
        await load()
    }

    /// The estimated one-rep max each level begins at, lightest first.
    func levels(_ exerciseId: String) async -> [(level: ScoreLevel, kg: Double)] {
        let insight = await center.service.insight(
            userId: context.userId, exerciseId: exerciseId, population: center.overview?.population ?? .gym
        )
        return (insight?.distribution?.levels ?? []).compactMap { marker in
            ScoreLevel.allCases.first { $0.localizationKey.hasSuffix(".\(marker.key)") }.map { ($0, marker.e1rmKg) }
        }
        .sorted { $0.1 < $1.1 }
    }

    func weightText(_ kg: Double) -> String { WeightFormat.string(kilograms: kg, unit: unit, locale: locale) }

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
