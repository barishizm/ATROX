import Foundation

/// The weekly look back: what was eaten and what the scale did say how much energy somebody really uses, where the formula
/// only knows the average person of that size. Where the numbers come from is in docs/BESLENME-BILIMI.md. An estimate,
/// not medical advice; nothing changes until the person agrees.
public struct EnergyCheckIn: Sendable, Equatable {
    public struct Day: Sendable, Equatable, Identifiable {
        public let date: Date
        /// Nil: nothing was logged.
        public let calories: Double?
        /// Whether the day is counted. A day that looks half logged starts out left; the person knows better.
        public var counts: Bool
        public var id: Date { date }
    }

    public struct WeighIn: Sendable, Equatable {
        public let date: Date
        public let kg: Double

        public init(date: Date, kg: Double) {
            self.date = date
            self.kg = kg
        }
    }

    /// What is still needed before the records say more than the formula.
    public enum Missing: Sendable, Equatable {
        case days(have: Int)
        case weighIns(have: Int)
        /// Enough weigh-ins, but all within a few days.
        case span
        /// The scale jumps too much for a line through it.
        case uncertain
        /// The last correction is less than a week old: it has not had time to show.
        case wait(until: Date)
    }

    public struct Result: Sendable, Equatable {
        /// Energy used a day according to the records, and how far off that may be (95 %).
        public let measured: Double
        public let margin: Double
        public let weeklyChangeKg: Double
        /// What the records add to the formula from now on.
        public let learned: Double
        /// What the plan was worked out from: today's person with the correction.
        public let input: EnergyPlanner.Input
        public let plan: EnergyPlan
        /// The target moves enough to matter.
        public let changesTarget: Bool
        /// The records say something else, but the limits of a safe target keep it where it is.
        public let isHeld: Bool
        /// More than 1 % of body weight a week.
        public let isLosingTooFast: Bool
    }

    /// Hall & Chow 2011: 28 days and more of weigh-ins for an interval (95 %) of less than 300 kcal a day.
    public static let windowDays = 28
    static let widestMargin = 300.0
    /// A week's worth of water leaves or comes when a plan starts; those days are no measure of energy.
    static let settlingDays = 7
    public static let neededDays = 14
    public static let neededWeighIns = 8
    static let neededSpanDays = 21.0
    /// Within one person the energy eaten varies by 23 % from day to day (Black 2000).
    static let dailyVariation = 0.23
    /// The scale is never trusted to better than this, however straight the line looks.
    static let scaleNoiseKg = 0.4
    /// How far the formula is taken to be off for one person (one standard deviation).
    static let formulaSpread = 0.10
    /// One check-in takes little away and gives back faster.
    static let largestStepDown = 150.0
    static let largestStepUp = 250.0

    public var days: [Day]
    public let weighIns: [WeighIn]
    let input: EnergyPlanner.Input
    let way: WeightPlan
    let current: NutritionTargetValues
    let waitsUntil: Date?

    /// `person`: today's numbers; the ones in the record may be a little behind. `today` is not finished and never counts.
    /// `eaten` may hold several entries a day.
    public init(
        record: TargetRecord, person: EnergyPlanner.Input, eaten: [(at: Date, calories: Double)], weighIns: [WeighIn], today: Date,
        calendar: Calendar = .current
    ) {
        let end = calendar.startOfDay(for: today)
        var start = calendar.date(byAdding: .day, value: -Self.windowDays, to: end) ?? end
        if let settled = calendar.date(byAdding: .day, value: Self.settlingDays, to: Self.begun(record)) {
            start = max(start, calendar.startOfDay(for: settled))
        }
        let length = max(calendar.dateComponents([.day], from: start, to: end).day ?? 0, 0)
        var sums: [Date: Double] = [:]
        for entry in eaten where entry.at >= start && entry.at < end { sums[calendar.startOfDay(for: entry.at), default: 0] += entry.calories }
        let target = Double(record.basis.values.calories)
        // Two usual swings below the target: more likely a forgotten dinner than a light day.
        let half = target * (1 - 2 * Self.dailyVariation)
        days = (0..<length).compactMap { offset in
            // Where the clock skips midnight, a day added is not the start of the day.
            guard let date = calendar.date(byAdding: .day, value: offset, to: start).map(calendar.startOfDay) else { return nil }
            let sum = sums[date].flatMap { $0 > 0 ? $0 : nil }
            return Day(date: date, calories: sum, counts: (sum ?? 0) >= half)
        }
        // Twice on the scale in one morning is one weigh-in.
        let counted = Dictionary(grouping: weighIns.filter { $0.date >= start && $0.date <= today }) { calendar.startOfDay(for: $0.date) }
        self.weighIns = counted.values.compactMap { day in
            day.map(\.date).min().map { WeighIn(date: $0, kg: day.map(\.kg).reduce(0, +) / Double(day.count)) }
        }.sorted { $0.date < $1.date }
        input = person.keeping(record.basis.input)
        way = record.hasReachedGoal ? WeightPlan(direction: .maintain) : record.plan
        current = record.basis.values
        let wait = record.basis.learnedAt.map { $0.addingTimeInterval(7 * 86_400) }
        waitsUntil = wait.flatMap { $0 > today ? $0 : nil }
    }

    /// Counts a logged day or leaves it out.
    public mutating func toggle(_ date: Date) {
        guard let index = days.firstIndex(where: { $0.date == date }), days[index].calories != nil else { return }
        days[index].counts.toggle()
    }

    /// The same look back with fresh numbers, counting the days `other` counted.
    public func keepingChoices(of other: EnergyCheckIn?) -> EnergyCheckIn {
        guard let other else { return self }
        let chosen = Dictionary(other.days.map { ($0.date, $0.counts) }, uniquingKeysWith: { first, _ in first })
        var next = self
        for day in days where chosen[day.date] ?? day.counts != day.counts { next.toggle(day.date) }
        return next
    }

    public var countedDays: [Day] { days.filter { $0.counts && $0.calories != nil } }

    /// When the next look back is worth taking: once the plan has had time to show, then every week.
    public static func nextDate(for record: TargetRecord) -> Date {
        if let checked = record.basis.checkedAt { return checked.addingTimeInterval(7 * 86_400) }
        return begun(record).addingTimeInterval(Double(settlingDays + windowDays) * 86_400)
    }

    /// Since when the person has been on this way: water moves whenever a deficit starts or ends.
    private static func begun(_ record: TargetRecord) -> Date { max(record.startedAt, record.basis.turnedAt ?? record.startedAt) }

    public var missing: [Missing] {
        var missing: [Missing] = []
        if countedDays.count < Self.neededDays { missing.append(.days(have: countedDays.count)) }
        if weighIns.count < Self.neededWeighIns {
            missing.append(.weighIns(have: weighIns.count))
        } else if let first = weighIns.first, let last = weighIns.last, last.date.timeIntervalSince(first.date) < Self.neededSpanDays * 86_400 {
            missing.append(.span)
        }
        if missing.isEmpty, let numbers, numbers.margin > Self.widestMargin { missing.append(.uncertain) }
        if let waitsUntil { missing.append(.wait(until: waitsUntil)) }
        return missing
    }

    /// Nil while something is missing.
    public var result: Result? {
        guard missing.isEmpty, let numbers else { return nil }
        var formula = input
        formula.learned = nil
        let expected = EnergyPlanner.maintenance(formula)
        // Formula and records are both uncertain: each counts as much as it can be trusted.
        let spread = expected * Self.formulaSpread
        let error = numbers.margin / 1.96
        let trust = spread * spread / (spread * spread + error * error)
        let before = EnergyPlanner.learned(input)
        let wanted = (numbers.measured - expected) * trust - before
        let isLosingTooFast = numbers.kgPerDay * 7 < -input.weightKg * EnergyPlanner.largestWeeklyLoss
        // Nothing is taken away from someone who loses too fast already, or who is not to lose weight at all.
        let largestStepDown = isLosingTooFast || !EnergyPlanner.allowsLoss(input) ? 0 : Self.largestStepDown
        let step = min(max(wanted, -largestStepDown), Self.largestStepUp)
        var next = input
        next.learned = ((before + step) / 10).rounded() * 10
        // The limits of the planner (20 % of the formula, nothing taken away under 18 or at a low weight) apply here too.
        next.learned = EnergyPlanner.learned(next)
        let plan = EnergyPlanner.plan(for: next, wanting: way)
        let changesTarget = abs(plan.values.calories - current.calories) >= TargetKeeper.smallestChange
        return Result(
            measured: numbers.measured, margin: numbers.margin, weeklyChangeKg: numbers.kgPerDay * 7, learned: next.learned ?? 0, input: next,
            plan: plan, changesTarget: changesTarget, isHeld: !changesTarget && abs(wanted) >= Double(TargetKeeper.smallestChange) * 1.5,
            isLosingTooFast: isLosingTooFast
        )
    }

    /// The straight line through the weigh-ins: kilograms at the first and the last of them.
    public var trend: (first: Double, last: Double)? {
        guard let line, let first = weighIns.first, let last = weighIns.last else { return nil }
        return (line.kg(first.date), line.kg(last.date))
    }

    // MARK: The sums

    private struct Line {
        var middle: Date
        var mean: Double
        var kgPerDay: Double
        /// Standard error of `kgPerDay`.
        var error: Double

        func kg(_ date: Date) -> Double { mean + kgPerDay * date.timeIntervalSince(middle) / 86_400 }
    }

    /// Least squares through the weigh-ins.
    private var line: Line? {
        guard weighIns.count >= 3, let start = weighIns.first?.date else { return nil }
        let count = Double(weighIns.count)
        let x = weighIns.map { $0.date.timeIntervalSince(start) / 86_400 }
        let y = weighIns.map(\.kg)
        let meanX = x.reduce(0, +) / count
        let meanY = y.reduce(0, +) / count
        let spread = x.reduce(0) { $0 + ($1 - meanX) * ($1 - meanX) }
        guard spread > 0 else { return nil }
        let slope = zip(x, y).reduce(0) { $0 + ($1.0 - meanX) * ($1.1 - meanY) } / spread
        let left = zip(x, y).reduce(0) { sum, point in
            let miss = point.1 - (meanY + slope * (point.0 - meanX))
            return sum + miss * miss
        }
        let noise = max((left / (count - 2)).squareRoot(), Self.scaleNoiseKg)
        return Line(middle: start.addingTimeInterval(meanX * 86_400), mean: meanY, kgPerDay: slope, error: noise / spread.squareRoot())
    }

    /// Energy used = energy eaten − energy that went into (or came out of) the body.
    private var numbers: (measured: Double, margin: Double, kgPerDay: Double)? {
        let eaten = countedDays.compactMap(\.calories)
        guard let line, !eaten.isEmpty else { return nil }
        let count = Double(eaten.count)
        let mean = eaten.reduce(0, +) / count
        // Days that were not counted may have been different ones.
        let unknown = max(1 - count / Double(max(days.count, 1)), 0)
        let eatenError = mean * Self.dailyVariation / count.squareRoot() * unknown.squareRoot()
        let scaleError = line.error * EnergyPlanner.kcalPerKg
        let margin = 1.96 * (eatenError * eatenError + scaleError * scaleError).squareRoot()
        return (mean - line.kgPerDay * EnergyPlanner.kcalPerKg, margin, line.kgPerDay)
    }
}

public extension TargetRecord {
    /// The record after a look back: with the new target, or only with the date when nothing is to change.
    func checked(_ result: EnergyCheckIn.Result?, at now: Date) -> TargetRecord {
        var next = self
        next.basis.checkedAt = now
        guard let result else { return next }
        next.basis.learnedAt = now
        next.basis.input = result.input
        next.basis.values = result.plan.values
        next.basis.change = nil
        if result.plan.guards.contains(.goalReached), !hasReachedGoal {
            next.basis.reached = true
            next.basis.turnedAt = now
        }
        return next
    }
}
