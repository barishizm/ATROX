import Foundation

/// The plan behind an automatic target, kept with it, so the target can follow the person. It lives in the newest
/// `goal_weight` row of the diary: amount = goal weight, quantity = weight at the start, label = "direction/pace",
/// text = what the calculation used.
public struct TargetRecord: Sendable, Equatable {
    public struct Basis: Sendable, Codable, Equatable {
        public var input: EnergyPlanner.Input
        public var values: NutritionTargetValues
        /// The goal of the profile when the plan was made: another goal later is a reason to look at the plan again.
        public var goal: Goal?
        /// The last time the target moved by itself: what it was, and since when. Cleared once it was seen.
        public var change: Change?
        /// The goal weight was reached; the weight is kept until it has clearly moved away again.
        public var reached: Bool?
        /// The last weekly look back the person answered.
        public var checkedAt: Date?
        /// The last look back that was put to use.
        public var learnedAt: Date?

        public init(
            input: EnergyPlanner.Input, values: NutritionTargetValues, goal: Goal? = nil, change: Change? = nil, reached: Bool? = nil,
            checkedAt: Date? = nil, learnedAt: Date? = nil
        ) {
            self.checkedAt = checkedAt
            self.learnedAt = learnedAt
            self.input = input
            self.values = values
            self.goal = goal
            self.change = change
            self.reached = reached
        }
    }

    public struct Change: Sendable, Codable, Equatable {
        public var old: NutritionTargetValues
        public var oldInput: EnergyPlanner.Input
        public var at: Date
        /// The goal weight had been reached before this change already.
        public var wasReached: Bool?

        public init(old: NutritionTargetValues, oldInput: EnergyPlanner.Input, at: Date, wasReached: Bool? = nil) {
            self.wasReached = wasReached
            self.old = old
            self.oldInput = oldInput
            self.at = at
        }
    }

    public var plan: WeightPlan
    public var startWeightKg: Double
    public var startedAt: Date
    public var basis: Basis

    public init(plan: WeightPlan, startWeightKg: Double, startedAt: Date, basis: Basis) {
        self.plan = plan
        self.startWeightKg = startWeightKg
        self.startedAt = startedAt
        self.basis = basis
    }

    /// Nil for a row without a plan: written by an older version, which kept only the goal weight.
    public init?(_ log: DiaryLogInput) {
        let parts = log.label.split(separator: "/").map(String.init)
        guard log.kind == .goalWeight, parts.count == 2, let direction = WeightDirection(rawValue: parts[0]),
              let pace = NutritionPace(rawValue: parts[1]), log.quantity > 0,
              let basis = try? Self.decoder.decode(Basis.self, from: Data(log.text.utf8)) else { return nil }
        self.init(
            plan: WeightPlan(direction: direction, pace: pace, goalWeightKg: direction == .maintain ? nil : log.amount),
            startWeightKg: log.quantity, startedAt: log.at, basis: basis
        )
    }

    public var log: DiaryLogInput {
        let text = (try? Self.encoder.encode(basis)).flatMap { String(bytes: $0, encoding: .utf8) } ?? ""
        return DiaryLogInput(
            kind: .goalWeight, at: startedAt, amount: plan.goalWeightKg ?? startWeightKg, quantity: startWeightKg,
            label: "\(plan.direction.rawValue)/\(plan.pace.rawValue)", text: text
        )
    }

    public var hasReachedGoal: Bool { basis.reached == true }

    /// The calculation behind today's target.
    public var energy: EnergyPlan { EnergyPlanner.plan(for: basis.input, wanting: hasReachedGoal ? WeightPlan(direction: .maintain) : plan) }

    /// Start (0) to goal (1); nil when there is no goal weight.
    public func progress(weightKg: Double) -> Double? {
        guard let goal = plan.goalWeightKg, abs(goal - startWeightKg) >= 0.1 else { return nil }
        if hasReachedGoal { return 1 }
        return min(max((weightKg - startWeightKg) / (goal - startWeightKg), 0), 1)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .sortedKeys
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

/// What made an automatic target move.
public enum TargetChangeReason: Sendable, Equatable {
    case goalReached
    case weight(old: Double, new: Double)
    case training(oldMinutes: Double, newMinutes: Double)
    /// Height, birthday or sex in the profile.
    case profile
}

public enum TargetKeeper {
    /// A target moves only when it matters: weight goes up and down by a kilogram within a day.
    public static let smallestChange = 50
    /// How far the weight may drift back from a reached goal before the plan starts again. Without it a morning 100 g above
    /// the goal would bring the whole deficit back.
    public static let resumeKg = 2.0

    /// The record with a target for today's `input`, or nil while the old one still fits.
    public static func updated(_ record: TargetRecord, input: EnergyPlanner.Input, now: Date) -> TargetRecord? {
        // Everyday movement was answered for this plan and the correction learnt from it; neither is in the profile.
        var input = input
        input.everyday = record.basis.input.everyday
        input.learned = record.basis.input.learned
        let old = record.basis
        let isKept = record.hasReachedGoal && !hasLeftGoal(record.plan, weightKg: input.weightKg)
        let new = EnergyPlanner.plan(for: input, wanting: isKept ? WeightPlan(direction: .maintain) : record.plan)
        let isReached = isKept || new.guards.contains(.goalReached)
        guard (isReached && !record.hasReachedGoal) || abs(new.values.calories - old.values.calories) >= smallestChange else { return nil }
        // Two moves before the first was seen are told as one.
        var change: TargetRecord.Change? = TargetRecord.Change(
            old: old.change?.old ?? old.values, oldInput: old.change?.oldInput ?? old.input, at: now,
            wasReached: old.change.map(\.wasReached) ?? old.reached
        )
        // There and back before anyone looked: nothing to tell.
        if let told = change, isReached == (told.wasReached == true), abs(new.values.calories - told.old.calories) < smallestChange { change = nil }
        var record = record
        record.basis = .init(
            input: input, values: new.values, goal: old.goal, change: change, reached: isReached ? true : nil, checkedAt: old.checkedAt,
            learnedAt: old.learnedAt
        )
        return record
    }

    private static func hasLeftGoal(_ plan: WeightPlan, weightKg: Double) -> Bool {
        guard let goal = plan.goalWeightKg else { return true }
        return switch plan.direction {
        case .lose: weightKg > goal + resumeKg
        case .gain: weightKg < goal - resumeKg
        case .maintain: true
        }
    }

    /// The reasons, the one that moved the target most first.
    public static func reasons(for record: TargetRecord) -> [TargetChangeReason] {
        guard let change = record.basis.change else { return [] }
        let old = change.oldInput
        let new = record.basis.input
        let wasReached = change.wasReached == true
        // Both sides of the change kept the weight: the deficit of the plan had no part in it.
        let wanted = wasReached && record.hasReachedGoal ? WeightPlan(direction: .maintain) : record.plan
        func effect(_ change: (inout EnergyPlanner.Input) -> Void) -> Int {
            var changed = old
            change(&changed)
            let before = EnergyPlanner.plan(for: old, wanting: wanted).values.calories
            return abs(EnergyPlanner.plan(for: changed, wanting: wanted).values.calories - before)
        }
        var found: [(TargetChangeReason, Int)] = []
        if old.weightKg != new.weightKg {
            let reached = record.hasReachedGoal && !wasReached
            found.append((reached ? .goalReached : .weight(old: old.weightKg, new: new.weightKg), effect { $0.weightKg = new.weightKg }))
        }
        if old.training.minutesPerWeek != new.training.minutesPerWeek {
            let reason = TargetChangeReason.training(oldMinutes: old.training.minutesPerWeek, newMinutes: new.training.minutesPerWeek)
            found.append((reason, effect { $0.training = new.training }))
        }
        if old.heightCm != new.heightCm || old.ageYears != new.ageYears || old.sex != new.sex {
            found.append((.profile, effect { $0.heightCm = new.heightCm; $0.ageYears = new.ageYears; $0.sex = new.sex }))
        }
        // A change that did not move the number is no reason for it.
        return found.filter { $0.1 >= 10 || $0.0 == .goalReached }.sorted { $0.1 > $1.1 }.map(\.0)
    }
}

/// How much to drink. EFSA 2010: 2.0 l of water a day for women and 2.5 l for men, about a fifth of it from food.
public enum WaterNeed {
    public static func drinksMl(sex: Sex?) -> Double { sex == .female ? 1750 : 2000 }
}
