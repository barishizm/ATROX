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

        public init(input: EnergyPlanner.Input, values: NutritionTargetValues, goal: Goal? = nil, change: Change? = nil) {
            self.input = input
            self.values = values
            self.goal = goal
            self.change = change
        }
    }

    public struct Change: Sendable, Codable, Equatable {
        public var old: NutritionTargetValues
        public var oldInput: EnergyPlanner.Input
        public var at: Date

        public init(old: NutritionTargetValues, oldInput: EnergyPlanner.Input, at: Date) {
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

    /// Start (0) to goal (1); nil when there is no goal weight.
    public func progress(weightKg: Double) -> Double? {
        guard let goal = plan.goalWeightKg, abs(goal - startWeightKg) >= 0.1 else { return nil }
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

    /// The record with a target for today's `input`, or nil while the old one still fits.
    public static func updated(_ record: TargetRecord, input: EnergyPlanner.Input, now: Date) -> TargetRecord? {
        // Everyday movement was answered for this plan; it is not in the profile.
        var input = input
        input.everyday = record.basis.input.everyday
        let new = EnergyPlanner.plan(for: input, wanting: record.plan)
        let old = record.basis
        let reached = new.guards.contains(.goalReached)
            && !EnergyPlanner.plan(for: old.input, wanting: record.plan).guards.contains(.goalReached)
        guard reached || abs(new.values.calories - old.values.calories) >= smallestChange else { return nil }
        // Two moves before the first was seen are told as one.
        let change = TargetRecord.Change(old: old.change?.old ?? old.values, oldInput: old.change?.oldInput ?? old.input, at: now)
        var record = record
        record.basis = .init(input: input, values: new.values, goal: old.goal, change: change)
        return record
    }

    /// The reasons, the one that moved the target most first.
    public static func reasons(for record: TargetRecord) -> [TargetChangeReason] {
        guard let old = record.basis.change?.oldInput else { return [] }
        let new = record.basis.input
        func effect(_ change: (inout EnergyPlanner.Input) -> Void) -> Int {
            var changed = old
            change(&changed)
            let before = EnergyPlanner.plan(for: old, wanting: record.plan).values.calories
            return abs(EnergyPlanner.plan(for: changed, wanting: record.plan).values.calories - before)
        }
        var found: [(TargetChangeReason, Int)] = []
        if old.weightKg != new.weightKg {
            let reached = EnergyPlanner.plan(for: new, wanting: record.plan).guards.contains(.goalReached)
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
