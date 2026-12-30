import DesignSystem
import Foundation

/// One ladder of round numbers to climb (workouts done, weeks in a row, weigh-ins): the rungs already reached and the
/// way to the next one. Derived from facts the app already has; nothing is stored.
struct Milestone: Equatable, Sendable {
    /// The count now.
    let value: Int
    /// The last rung reached; 0 before the first.
    let reached: Int
    /// The next rung; equal to `reached` once the top is passed.
    let target: Int
    /// Rungs reached so far (0 before the first).
    let tier: Int
    /// Rungs on the ladder.
    let tiers: Int

    var isComplete: Bool { tier == tiers }

    /// 0…1 of the next rung, the same ratio the row prints as "value / target" (so "1 / 5" fills a fifth).
    var fraction: Double {
        guard !isComplete, target > 0 else { return 1 }
        return min(max(Double(value) / Double(target), 0), 1)
    }

    /// The rungs of each ladder. Small first steps so the first week already moves something.
    enum Ladder {
        static let workouts = [1, 5, 10, 25, 50, 100, 250, 500, 1000]
        static let streakWeeks = [1, 2, 4, 8, 12, 26, 52]
        static let weighIns = [1, 5, 10, 25, 50, 100]
    }

    /// `ladder` ascending and non-empty.
    static func progress(_ value: Int, ladder: [Int]) -> Milestone {
        let value = max(value, 0)
        let tier = ladder.lastIndex { $0 <= value }.map { $0 + 1 } ?? 0
        let reached = tier > 0 ? ladder[tier - 1] : 0
        let target = tier < ladder.count ? ladder[tier] : reached
        return Milestone(value: value, reached: reached, target: target, tier: tier, tiers: ladder.count)
    }
}

/// The strength score as a level to climb: the level now, the next one and the points still to go.
struct LevelProgress: Equatable, Sendable {
    let level: ScoreLevel
    let next: ScoreLevel?
    /// 0…1 inside the current level's band.
    let fraction: Double
    /// Whole points to the next level, counted from the score as shown (rounded), so "38" reads "2 points"; nil at Elite.
    let pointsToNext: Int?

    /// Lower bound of each level, from docs/03-ML-MODEL.md (the same bands `ScoreLevel(score:)` uses).
    static func lowerBound(_ level: ScoreLevel) -> Double {
        switch level {
        case .beginner: 0
        case .developing: 20
        case .intermediate: 40
        case .advanced: 60
        case .expert: 80
        case .elite: 95
        }
    }

    /// From where the level begins to where the next one does.
    static func band(_ level: ScoreLevel) -> ClosedRange<Double> {
        let next = ScoreLevel(rawValue: level.rawValue + 1)
        return lowerBound(level)...(next.map(lowerBound) ?? 100)
    }

    init(score: Double) {
        let score = score.isFinite ? min(max(score, 0), 100) : 0
        level = ScoreLevel(score: score)
        next = ScoreLevel(rawValue: level.rawValue + 1)
        let floor = Self.lowerBound(level)
        let ceiling = next.map(Self.lowerBound) ?? 100
        fraction = ceiling > floor ? min(max((score - floor) / (ceiling - floor), 0), 1) : 1
        let shown = Int(score.rounded())
        pointsToNext = next.map { max(1, Int(Self.lowerBound($0)) - shown) }
    }
}
