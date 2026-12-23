import Foundation

/// A daily calorie and macro target.
public struct NutritionTargetValues: Sendable, Codable, Equatable {
    public var calories: Int
    public var proteinG: Int
    public var carbsG: Int
    public var fatG: Int

    public init(calories: Int, proteinG: Int, carbsG: Int, fatG: Int) {
        self.calories = calories
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
    }
}

public enum WeightDirection: String, Sendable, Codable, CaseIterable {
    case lose, maintain, gain

    /// What the goal of the profile suggests; the person decides.
    public init(goal: Goal) {
        switch goal {
        case .fatLoss: self = .lose
        case .muscleGain: self = .gain
        case .strength, .generalHealth: self = .maintain
        }
    }
}

/// How hard the calorie adjustment is pushed.
public enum NutritionPace: String, Sendable, Codable, CaseIterable {
    case gentle, steady, fast

    /// 1…3
    var size: Int { (Self.allCases.firstIndex(of: self) ?? 0) + 1 }
}

/// What the person wants their weight to do.
public struct WeightPlan: Sendable, Equatable {
    public var direction: WeightDirection
    public var pace: NutritionPace
    /// Where it should end; nil when the weight is meant to stay.
    public var goalWeightKg: Double?

    public init(direction: WeightDirection, pace: NutritionPace = .steady, goalWeightKg: Double? = nil) {
        self.direction = direction
        self.pace = pace
        self.goalWeightKg = goalWeightKg
    }

    /// The seven stops of the dial on the plan page: -3 (lose, fast) … 0 (stay) … 3 (gain, fast).
    public var stop: Int {
        switch direction {
        case .lose: -pace.size
        case .maintain: 0
        case .gain: pace.size
        }
    }

    public init(stop: Int, goalWeightKg: Double? = nil) {
        let pace = NutritionPace.allCases.first { $0.size == abs(stop) } ?? (stop == 0 ? .steady : .fast)
        let direction: WeightDirection = stop < 0 ? .lose : stop > 0 ? .gain : .maintain
        self.init(direction: direction, pace: pace, goalWeightKg: goalWeightKg)
    }
}

/// How much somebody trains: from the training log once it covers four weeks, from the plan until then.
public struct TrainingLoad: Sendable, Codable, Equatable {
    public var minutesPerWeek: Double
    public var isMeasured: Bool

    public init(minutesPerWeek: Double, isMeasured: Bool) {
        self.minutesPerWeek = minutesPerWeek
        self.isMeasured = isMeasured
    }

    static let weeks = 4.0
    /// How long a planned workout is taken to last.
    static let plannedMinutes = 60.0
    /// A workout left running overnight is no nine-hour workout.
    static let longest = 150.0

    /// `workouts` are the finished ones of any age; `firstWorkout` says since when there is a log at all.
    public static func from(
        workouts: [(start: Date, end: Date)], firstWorkout: Date?, weeklyFrequency: Int, now: Date
    ) -> TrainingLoad {
        let since = now.addingTimeInterval(-weeks * 7 * 86_400)
        guard let firstWorkout, firstWorkout <= since else {
            return TrainingLoad(minutesPerWeek: Double(max(weeklyFrequency, 0)) * plannedMinutes, isMeasured: false)
        }
        let minutes = workouts.filter { $0.start >= since && $0.start <= now }
            .reduce(0) { $0 + min(max($1.end.timeIntervalSince($1.start) / 60, 0), longest) }
        return TrainingLoad(minutesPerWeek: minutes / weeks, isMeasured: true)
    }
}

/// Why a plan differs from what was asked for. Each one is said on screen.
public enum EnergyGuard: String, Sendable, CaseIterable {
    /// Under 18 nobody is given a deficit.
    case minor
    /// At a BMI under 18.5 nobody is given a deficit.
    case underweight
    /// The goal weight is reached: the plan now keeps the weight.
    case goalReached
    /// The deficit was made smaller (750 kcal a day, 1 % of body weight a week).
    case deficitLimited
    /// The target was lifted to the lowest amount the app will suggest.
    case floor
}

/// A target and every number that led to it.
public struct EnergyPlan: Sendable, Equatable {
    /// What the body uses lying still, per day.
    public let resting: Double
    /// What everyday life adds to it, without the training.
    public let everyday: Double
    /// What the training adds, spread over the week.
    public let training: Double
    /// What the weekly look back added to the formula or took from it; 0 before the first one.
    public let learned: Double
    /// What is taken off or added for the goal; 0 to keep the weight.
    public let adjustment: Double
    /// What the plan really does, which can differ from what was asked for.
    public let direction: WeightDirection
    public let guards: Set<EnergyGuard>
    /// The lowest calorie target the app accepts for this person.
    public let floor: Int
    public let values: NutritionTargetValues

    public var maintenance: Double { resting + everyday + training + learned }
    /// The change a week this plan aims at, in kilograms (negative = loss).
    public var weeklyChangeKg: Double { adjustment * 7 / EnergyPlanner.kcalPerKg }
}

/// Everyday energy need and the target made from it. The studies behind every number, and which numbers are our own
/// careful choice, are in docs/BESLENME-BILIMI.md. All of it is an estimate, not medical advice.
public enum EnergyPlanner {
    public struct Input: Sendable, Codable, Equatable {
        public var sex: Sex
        public var ageYears: Int
        public var heightCm: Double
        public var weightKg: Double
        /// Movement outside the training.
        public var everyday: ActivityLevel
        public var training: TrainingLoad
        /// kcal a day the records of this person say more or less than the formula (`EnergyCheckIn`).
        public var learned: Double?

        public init(
            sex: Sex, ageYears: Int, heightCm: Double, weightKg: Double, everyday: ActivityLevel, training: TrainingLoad, learned: Double? = nil
        ) {
            self.learned = learned
            self.sex = sex
            self.ageYears = ageYears
            self.heightCm = heightCm
            self.weightKg = weightKg
            self.everyday = everyday
            self.training = training
        }

        var bmi: Double { weightKg / ((heightCm / 100) * (heightCm / 100)) }
    }

    public static let adultAge = 18
    /// The rule of 3500 kcal per pound (Wishnofsky 1958). Good enough for a week, too hopeful for a year (Hall 2008, 2011).
    static let kcalPerKg = 7700.0
    static let underweightBMI = 18.5
    static let largestDeficit = 750.0
    static let largestWeeklyLoss = 0.01
    static let largestLearnedShare = 0.20
    /// Resistance training, several exercises (Compendium of Physical Activities 2011, 02054), without the 1 MET of rest.
    static let trainingNetMET = 3.5 - 1

    // MARK: Expenditure

    /// Mifflin–St Jeor for adults. It was made from people of 19 and older, so younger ones get Schofield (10–18 years).
    /// Without a sex: the middle of both.
    public static func restingRate(_ input: Input) -> Double {
        let w = input.weightKg
        let young = input.ageYears <= 18
        let shared = 10 * w + 6.25 * input.heightCm - 5 * Double(input.ageYears)
        let male = young ? 17.686 * w + 658.2 : shared + 5
        let female = young ? 13.384 * w + 692.6 : shared - 161
        switch input.sex {
        case .male: return male
        case .female: return female
        case .unspecified: return (male + female) / 2
        }
    }

    public static func trainingPerDay(_ input: Input) -> Double {
        trainingNetMET * input.weightKg * input.training.minutesPerWeek / 60 / 7
    }

    private static func formula(_ input: Input) -> Double { restingRate(input) * input.everyday.everydayFactor + trainingPerDay(input) }

    /// What the records are allowed to change: a fifth of the formula, and nothing downwards for someone who is not to
    /// lose weight.
    static func learned(_ input: Input) -> Double {
        let limit = formula(input) * largestLearnedShare
        return min(max(input.learned ?? 0, allowsLoss(input) ? -limit : 0), limit)
    }

    /// Energy used a day, everything counted.
    static func maintenance(_ input: Input) -> Double { formula(input) + learned(input) }

    // MARK: Limits

    /// 1200 kcal for women and 1500 for men is the lower end of what AHA/ACC/TOS 2013 prescribe for weight loss.
    static func guidelineMinimum(_ sex: Sex) -> Double { sex == .female ? 1200 : 1500 }

    /// The lowest target anyone can have here, typed or calculated: the guideline's, and never less than the body uses at
    /// rest. Under 18, or at a BMI under 18.5, it is what keeps the weight.
    public static func floor(_ input: Input) -> Int {
        let resting = restingRate(input)
        let least = allowsLoss(input) ? resting : maintenance(input)
        return rounded(max(least, guidelineMinimum(input.sex)), .up)
    }

    /// The lowest weight that can be a goal: the lower end of the healthy range.
    public static func lowestGoalWeight(heightCm: Double) -> Double {
        (underweightBMI * (heightCm / 100) * (heightCm / 100) * 2).rounded(.up) / 2
    }

    /// Whether losing weight may be offered at all.
    public static func allowsLoss(_ input: Input) -> Bool { input.ageYears >= adultAge && input.bmi >= underweightBMI }

    // MARK: Target

    static func share(_ plan: WeightPlan) -> Double {
        switch (plan.direction, plan.pace) {
        case (.maintain, _): 0
        case (.lose, .gentle): -0.10
        case (.lose, .steady): -0.20
        case (.lose, .fast): -0.25
        case (.gain, .gentle): 0.05
        case (.gain, .steady): 0.10
        case (.gain, .fast): 0.15
        }
    }

    public static func plan(for input: Input, wanting wanted: WeightPlan) -> EnergyPlan {
        var guards: Set<EnergyGuard> = []
        var direction = wanted.direction
        if direction == .lose, input.ageYears < adultAge {
            guards.insert(.minor)
            direction = .maintain
        } else if direction == .lose, input.bmi < underweightBMI {
            guards.insert(.underweight)
            direction = .maintain
        } else if let goal = wanted.goalWeightKg,
                  (direction == .lose && input.weightKg <= goal) || (direction == .gain && input.weightKg >= goal) {
            guards.insert(.goalReached)
            direction = .maintain
        }

        let resting = restingRate(input)
        let everyday = resting * (input.everyday.everydayFactor - 1)
        let training = trainingPerDay(input)
        let learned = learned(input)
        let maintenance = resting + everyday + training + learned

        var adjustment = direction == .maintain ? 0 : maintenance * share(wanted)
        if direction == .lose {
            let limit = min(largestDeficit, input.weightKg * largestWeeklyLoss * kcalPerKg / 7)
            if -adjustment > limit {
                adjustment = -limit
                guards.insert(.deficitLimited)
            }
        }
        let floor = floor(input)
        var calories = rounded(maintenance + adjustment, .toNearestOrAwayFromZero)
        if calories < floor {
            calories = floor
            if allowsLoss(input) { guards.insert(.floor) }
            adjustment = direction == .lose ? min(Double(floor) - maintenance, 0) : adjustment
        }
        return EnergyPlan(
            resting: resting, everyday: everyday, training: training, learned: learned, adjustment: adjustment, direction: direction, guards: guards,
            floor: floor, values: macros(calories: calories, input: input, losing: direction == .lose)
        )
    }

    /// Protein by body weight, a quarter of the energy from fat, carbohydrates fill the rest.
    public static func macros(calories: Int, input: Input, losing: Bool) -> NutritionTargetValues {
        // Fat tissue needs no extra protein: above a BMI of 30 the weight at 30 counts.
        let reference = min(input.weightKg, 30 * (input.heightCm / 100) * (input.heightCm / 100))
        let wanted = (reference * (losing ? 2.0 : 1.6)).rounded()
        let protein = Int(min(wanted, (Double(calories) * 0.35 / 4).rounded(.down)))
        let fat = Int((Double(calories) * 0.25 / 9).rounded())
        let carbs = max(0, Int((Double(calories - protein * 4 - fat * 9) / 4).rounded()))
        return NutritionTargetValues(calories: calories, proteinG: protein, carbsG: carbs, fatG: fat)
    }

    /// Roughly how many weeks to the goal weight, as a range; nil when the plan does not lead there. The first number has
    /// the plan recalculated every week, as the app does; the second leaves room for the weeks that go differently.
    public static func weeksToGoal(for input: Input, wanting wanted: WeightPlan) -> ClosedRange<Int>? {
        guard wanted.goalWeightKg != nil else { return nil }
        var now = input
        var weeks = 0
        while weeks < 260 {
            let plan = plan(for: now, wanting: wanted)
            if plan.guards.contains(.goalReached) { return weeks == 0 ? nil : weeks...Int((Double(weeks) * 1.5).rounded(.up)) }
            guard abs(plan.weeklyChangeKg) >= 0.02 else { return nil }
            now.weightKg += plan.weeklyChangeKg
            weeks += 1
        }
        return nil
    }

    /// A first goal that is worth reaching: 5 % less (the guideline's first step is 5–10 %) or 3 % more.
    public static func suggestedGoalWeight(for input: Input, direction: WeightDirection) -> Double? {
        let half = { (kg: Double) in (kg * 2).rounded() / 2 }
        switch direction {
        case .maintain: return nil
        case .lose: return max(half(input.weightKg * 0.95), lowestGoalWeight(heightCm: input.heightCm))
        case .gain: return half(input.weightKg * 1.03)
        }
    }

    private static func rounded(_ value: Double, _ rule: FloatingPointRoundingRule) -> Int { Int((value / 10).rounded(rule)) * 10 }
}

public extension ActivityLevel {
    /// Everyday life without the training, as a multiple of the resting rate. Inside the FAO/WHO/UNU 2004 ranges:
    /// 1.40–1.69 sedentary or light, 1.70–1.99 active. The old "very active" counted the training in; it does not any more.
    var everydayFactor: Double {
        switch self {
        case .sedentary: 1.40
        case .light: 1.55
        case .moderate: 1.70
        case .active, .veryActive: 1.85
        }
    }
}
