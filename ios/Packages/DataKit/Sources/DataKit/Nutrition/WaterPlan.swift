import Foundation

/// The day's drinking goal and the parts it is made of, in millilitres.
public struct WaterPlan: Sendable, Equatable {
    /// Body and everyday life: weight, sex, age and movement outside the training.
    public let baseMl: Double
    /// Sweat of the training logged that day.
    public let trainingMl: Double
    /// Heat and humidity of the day.
    public let weatherMl: Double
    /// The parts together, never above the most the app will suggest.
    public let goalMl: Double

    public var isLimited: Bool { goalMl < baseMl + trainingMl + weatherMl }
}

/// How much to drink. The studies behind every number, and which numbers are our own careful choice, are in
/// docs/BESLENME-BILIMI.md. An estimate, not medical advice.
public enum WaterPlanner {
    public struct Weather: Sendable, Codable, Equatable {
        /// Mean air temperature of the day: the equation was made with that, not with the day's high.
        public var celsius: Double
        /// Relative humidity, 0…100.
        public var humidityPct: Double

        public init(celsius: Double, humidityPct: Double) {
            self.celsius = celsius
            self.humidityPct = humidityPct
        }
    }

    public struct Exercise: Sendable, Equatable {
        public var minutes: Double
        /// 6 MET and up.
        public var isVigorous: Bool

        public init(minutes: Double, isVigorous: Bool = false) {
            self.minutes = minutes
            self.isVigorous = isVigorous
        }
    }

    public struct Input: Sendable, Equatable {
        public var sex: Sex
        public var ageYears: Int
        /// Nil: an ordinary weight for the sex.
        public var weightKg: Double?
        public var everyday: ActivityLevel
        public var exercise: [Exercise]
        /// Nil: mild weather, which adds nothing.
        public var weather: Weather?

        public init(
            sex: Sex, ageYears: Int, weightKg: Double?, everyday: ActivityLevel = .light, exercise: [Exercise] = [], weather: Weather? = nil
        ) {
            self.sex = sex
            self.ageYears = ageYears
            self.weightKg = weightKg
            self.everyday = everyday
            self.exercise = exercise
            self.weather = weather
        }
    }

    /// The weather EFSA's "moderate" stands for here; only what is above it adds to the goal.
    static let mild = Weather(celsius: 15, humidityPct: 50)
    /// About 85 % of the turnover is drunk and eaten (Yamada 2022); a fifth of that comes with food (EFSA 2010).
    static let drinkShare = 0.85 * 0.8
    /// Sweat per kg and hour: half a litre at 70 kg, the low end of what adults lose in exercise (NATA 2017).
    static let sweatMlPerKgHour = 7.0
    /// 0.84 l at 70 kg, about what soccer and basketball players lose (Barnes 2019).
    static let vigorousSweatMlPerKgHour = 12.0
    /// A workout left running overnight is no nine-hour workout.
    static let longestMinutes = 240.0
    static let mostWeatherMl = 1000.0
    /// The most the app will suggest. Too much water is dangerous as well (hyponatremia).
    public static let mostMl = 4000.0
    /// What somebody may set by hand.
    public static let customRange = 1000.0...5000.0
    static let step = 50.0

    /// Water turnover in ml a day of a non-athlete at sea level: Yamada et al. 2022, equation 1.
    /// `male`: 1 for men, 0 for women.
    static func turnoverMl(pal: Double, weightKg: Double, male: Double, ageYears: Double, weather: Weather) -> Double {
        1076 * pal + 14.34 * weightKg + 374.9 * male + 5.823 * weather.humidityPct
            - 0.3529 * ageYears * ageYears + 24.78 * ageYears
            + 1.865 * weather.celsius * weather.celsius - 19.66 * weather.celsius - 713.1
    }

    public static func plan(for input: Input) -> WaterPlan {
        let male: Double = switch input.sex {
        case .male: 1
        case .female: 0
        case .unspecified: 0.5
        }
        let weight = min(max(input.weightKg ?? 60 + 15 * male, 35), 200)
        // Adults only are in the equation we use; older people need no less, they only feel it less (EFSA).
        let age = Double(min(max(input.ageYears, 18), 65))
        func turnover(_ weather: Weather) -> Double {
            turnoverMl(pal: input.everyday.everydayFactor, weightKg: weight, male: male, ageYears: age, weather: weather)
        }
        // Never under what EFSA has women (1.6 l) and men (2.0 l) drink.
        let base = max(turnover(mild) * drinkShare, 1600 + 400 * male)

        let sweat = input.exercise.reduce(0) { sum, exercise in
            let hours = min(max(exercise.minutes, 0), longestMinutes) / 60
            return sum + hours * weight * (exercise.isVigorous ? vigorousSweatMlPerKgHour : sweatMlPerKgHour)
        }

        // Cold days add nothing. Damp air counts only as far as it is warm, or a rainy winter day would ask for more.
        let weather = input.weather.map { day in
            let celsius = min(max(day.celsius, mild.celsius), 40)
            let warmth = min((celsius - mild.celsius) / 10, 1)
            let humidity = mild.humidityPct + (min(max(day.humidityPct, 0), 100) - mild.humidityPct) * warmth
            let more = turnover(Weather(celsius: celsius, humidityPct: humidity)) - turnover(mild)
            return min(max(more * drinkShare, 0), mostWeatherMl)
        } ?? 0

        // Each part is rounded, so what the page lists adds up to the goal.
        let parts = [base, sweat, weather].map { ($0 / step).rounded() * step }
        return WaterPlan(baseMl: parts[0], trainingMl: parts[1], weatherMl: parts[2], goalMl: min(parts.reduce(0, +), mostMl))
    }
}

/// The goal of days from before it was personal (EFSA 2010, one number per sex). Kept so their XP stays what it was.
public enum WaterNeed {
    public static func drinksMl(sex: Sex?) -> Double { sex == .female ? 1750 : 2000 }
}
