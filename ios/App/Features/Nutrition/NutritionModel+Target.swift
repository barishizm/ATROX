import DataKit
import Foundation

/// The daily target: made from a plan, following the person, or typed in.
extension NutritionModel {
    /// The target moved by itself and nobody has seen it yet.
    var targetChange: TargetRecord.Change? { target?.mode == .auto ? record?.basis.change : nil }

    /// Calculated by an older version of the app. It stays until the person has looked at the new calculation.
    var targetIsOutdated: Bool { target?.mode == .auto && record == nil && profile?.weightKg != nil }

    /// The profile has a new goal that asks for another direction than the plan has.
    var goalAsksForNewPlan: Bool {
        guard target?.mode == .auto, let record, let profile, let planned = record.basis.goal, planned != profile.goal else { return false }
        return WeightDirection(goal: profile.goal) != record.plan.direction
    }

    /// Typed in, and by now below what is safe: a birthday was corrected, or the weight came down. The number stays the
    /// person's own; it is only said.
    var typedTargetIsTooLow: Bool {
        guard let target, target.mode == .manual, let targetFloor else { return false }
        return target.values.calories < targetFloor
    }

    var trainedOnShownDay: Bool { profile?.trainedDays.contains(calendar.startOfDay(for: day)) == true }

    /// The lowest target that can be typed in; nil without a weight.
    var targetFloor: Int? { profile?.input(everyday: everyday ?? .sedentary).map(EnergyPlanner.floor) }

    private var everyday: ActivityLevel? { record?.basis.input.everyday ?? target?.activity }

    /// How far the weight has come; nil without a goal weight.
    var goalProgress: Double? { weightKg.flatMap { record?.progress(weightKg: $0) } }

    /// What is left to the goal weight; nil without one, or once it is reached.
    var weightToGoalKg: Double? {
        guard let record, let goal = record.plan.goalWeightKg, let weightKg, let progress = goalProgress, progress < 1 else { return nil }
        return abs(goal - weightKg)
    }

    /// Only the target, for keeping it up to date in the background.
    func follow() async {
        profile = await loadProfile()
        try? await reloadTarget()
    }

    func reloadTarget() async throws {
        target = try await repository.target(userId: userId)
        let row = try? await diary?.latest(userId: userId, kind: .goalWeight)
        record = row.flatMap { TargetRecord($0.input) }
        recordId = record == nil ? nil : row?.id
        await followThePerson()
    }

    /// The weight, the profile or the training changed: a calculated target goes along, and says why.
    private func followThePerson() async {
        guard target?.mode == .auto, let record, let recordId, let diary,
              let input = profile?.input(everyday: record.basis.input.everyday),
              let moved = TargetKeeper.updated(record, input: input, now: now()) else { return }
        guard await store(moved.basis.values, mode: .auto, everyday: input.everyday) else { return }
        self.record = moved
        _ = try? await diary.update(id: recordId, with: moved.log)
    }

    /// Uses the calculated target of a plan, and keeps the plan so the target can follow the person.
    func use(_ plan: WeightPlan, input: EnergyPlanner.Input) async -> Bool {
        guard let diary else { return false }
        let energy = EnergyPlanner.plan(for: input, wanting: plan)
        let values = energy.values
        guard await store(values, mode: .auto, everyday: input.everyday) else { return false }
        let basis = TargetRecord.Basis(
            input: input, values: values, goal: profile?.goal, reached: energy.guards.contains(.goalReached) ? true : nil
        )
        var next = TargetRecord(plan: plan, startWeightKg: input.weightKg, startedAt: now(), basis: basis)
        // One correction a week, whatever plan it is used in.
        next.basis.learnedAt = record?.basis.learnedAt
        // The same goal at another pace: the way so far still counts.
        let goesOn = record?.plan.direction == plan.direction && record?.plan.goalWeightKg == plan.goalWeightKg
        if goesOn, let record, let recordId {
            next.startWeightKg = record.startWeightKg
            next.startedAt = record.startedAt
            next.basis.checkedAt = record.basis.checkedAt
            next.basis.turnedAt = record.basis.turnedAt
            guard await (try? diary.update(id: recordId, with: next.log)) != nil else { return false }
        } else {
            guard let row = try? await diary.add(next.log, userId: userId) else { return false }
            recordId = row.id
        }
        record = next
        return true
    }

    /// Saves typed numbers. Below the safe amount nothing is saved. `input`: what the page calculated with, when it asked.
    func useTyped(_ values: NutritionTargetValues, input: EnergyPlanner.Input? = nil) async -> Bool {
        if let floor = input.map(EnergyPlanner.floor) ?? targetFloor, values.calories < floor { return false }
        guard await store(values, mode: .manual, everyday: input?.everyday ?? everyday ?? .light) else { return false }
        await seenTargetChange()
        return true
    }

    /// The person read why the target moved.
    func seenTargetChange() async {
        guard var record, record.basis.change != nil, let recordId, let diary else { return }
        record.basis.change = nil
        self.record = record
        _ = try? await diary.update(id: recordId, with: record.log)
    }

    /// Not when the old number has become too low: a corrected birthday or a lower weight can make it so.
    var canTakeBackTargetChange: Bool { targetChange.map { $0.old.calories >= targetFloor ?? 0 } ?? false }

    /// Back to the numbers from before the target moved. They are the person's own from now on, so they stay.
    func takeBackTargetChange() async {
        guard canTakeBackTargetChange, let old = targetChange?.old else { return }
        guard await store(old, mode: .manual, everyday: record?.basis.input.everyday ?? .light) else { return }
        await seenTargetChange()
    }

    func store(_ values: NutritionTargetValues, mode: TargetMode, everyday: ActivityLevel) async -> Bool {
        do {
            target = try await repository.setTarget(NutritionTargetInput(mode: mode, values: values, activity: everyday), userId: userId)
            return true
        } catch {
            return false
        }
    }
}
