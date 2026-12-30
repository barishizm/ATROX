import Foundation
import StrengthKit

/// Everything the e1RM chart of one exercise shows (P068): sessions with record flags, the trend line, the
/// 4/8/12-week forecast band, plateau zones and the progress score.
public struct ExerciseProgress: Sendable, Equatable {
    public var exerciseId: String
    public var points: [ProgressPoint]
    public var trend: ProgressAnalyzer.Trend
    public var trendLine: [TrendPoint]
    public var forecast: [ForecastBand]
    public var plateauZones: [PlateauZone]
    public var plateau: ProgressAnalyzer.PlateauStatus
    public var score: ProgressAnalyzer.Score
    public var today: Int
}

extension ScoreService {
    /// Best e1RM per training day of one exercise; only sets the e1RM model trusts count (same bar as the score).
    static func progressSessions(
        _ sets: [ScoredSet], exercise: TaxonomyExercise, model: StrengthModel, user: ScoringUser
    ) -> [ProgressAnalyzer.Session] {
        let minimum = model.params.currentStrength.minSetConfidence
        var best: [Int: Double] = [:]
        for item in sets where !item.set.isWarmup {
            guard let estimate = try? model.scoreSet(exercise, item.set, user: user), estimate.confidence >= minimum,
                  estimate.valueKg.isFinite, estimate.valueKg > 0 else { continue }
            best[item.set.day] = max(best[item.set.day] ?? 0, estimate.valueKg)
        }
        return best.keys.sorted().map { ProgressAnalyzer.Session(day: Double($0), e1rmKg: best[$0] ?? 0) }
    }

    /// How much of the estimate is the body itself, per exercise that lifts it (pull-ups, dips), at today's weight. What is
    /// left of the estimate is the added load: the part training moves and a weigh-in hardly does.
    public func bodyweightShares(userId: UUID) async -> [String: Double] {
        guard let scoring = await currentScoringModel(), case .success(let user) = currentUser(userId: userId) else { return [:] }
        return scoring.model.exercises.filter { $0.value.scoringType == "bodyweight_loaded" }
            .compactMapValues { exercise in exercise.bwFraction.map { $0 * user.bodyweightKg } }
    }

    /// The estimate of a single set exactly as the score sees it; the plain formula for exercises the model does not know.
    public func setEstimate(userId: UUID) async -> @Sendable (String, SetInput) -> Double? {
        guard let model = await currentScoringModel()?.model, case .success(let user) = currentUser(userId: userId) else {
            return { TrainingRecapBuilder.plainEstimate($0, $1) }
        }
        let minimum = model.params.currentStrength.minSetConfidence
        return { id, set in
            guard let exercise = model.exercises[ScoreCalculator.scoringId(id)] else { return TrainingRecapBuilder.plainEstimate(id, set) }
            let scored = ScoringSet(day: 0, weightKg: set.weightKg, reps: set.reps, rir: set.rir.map(Double.init), isWarmup: false)
            guard let estimate = try? model.scoreSet(exercise, scored, user: user), estimate.confidence >= minimum else { return nil }
            return estimate.valueKg
        }
    }

    /// e1RM history, trend, forecast, plateau zones and progress score of one exercise; nil when it cannot be scored.
    public func exerciseProgress(userId: UUID, exerciseId: String, population: ReferencePopulation) async -> ExerciseProgress? {
        guard let scoring = await currentScoringModel(), case .success(let user) = currentUser(userId: userId) else { return nil }
        let id = ScoreCalculator.scoringId(exerciseId)
        let model = scoring.model
        guard let exercise = model.exercises[id], exercise.scoringType != "reps_only",
              let sets = (try? loadScoredSets(userId: userId, exerciseIds: [id]))?[id], !sets.isEmpty else { return nil }
        let today = ScoreCalculator.dayNumber(currentDate(), calendar: currentCalendar)
        let sessions = Self.progressSessions(sets, exercise: exercise, model: model, user: user)
        guard !sessions.isEmpty else { return nil }
        let percentile = ScoreCalculator.evaluate(id, sets: sets, model: model, user: user, population: population, asOfDay: today)?.score.score ?? 50
        return Self.progress(id, sessions: sessions, params: model.params.progress, percentile: percentile, trainingYears: nil, today: today,
            calendar: currentCalendar)
    }

    /// The estimated 1RM of each training day of the last weeks, oldest first: the curve of a small picture, without its analysis.
    public func estimates(userId: UUID, exerciseId: String, weeks: Int) async -> [ProgressPoint] {
        guard let scoring = await currentScoringModel(), case .success(let user) = currentUser(userId: userId) else { return [] }
        let id = ScoreCalculator.scoringId(exerciseId)
        guard let exercise = scoring.model.exercises[id], exercise.scoringType != "reps_only",
              let sets = (try? loadScoredSets(userId: userId, exerciseIds: [id]))?[id] else { return [] }
        let since = ScoreCalculator.dayNumber(currentDate(), calendar: currentCalendar) - weeks * 7
        let sessions = Self.progressSessions(sets, exercise: exercise, model: scoring.model, user: user)
        return ProgressSeries.points(sessions, calendar: currentCalendar).filter { $0.day > since }
    }

    static func progress(
        _ id: String, sessions: [ProgressAnalyzer.Session], params: ProgressParams, percentile: Double, trainingYears: Double?,
        today: Int, calendar: Calendar
    ) -> ExerciseProgress {
        let analyzer = ProgressAnalyzer(params: params)
        let trend = analyzer.trend(sessions)
        let forecast = try? analyzer.forecast(trend, percentile: percentile, trainingYears: trainingYears)
        let points = ProgressSeries.points(sessions, calendar: calendar)
        var line: [TrendPoint] = []
        if let last = points.last, let first = points.first {
            let windowStart = max(first.day, last.day - Int((params.trend.windowWeeksMax * 7).rounded()))
            line = ProgressSeries.trendLine(trend, window: windowStart...last.day, calendar: calendar)
        }
        return ExerciseProgress(
            exerciseId: id, points: points, trend: trend, trendLine: line,
            forecast: points.last.flatMap { last in forecast.map { ProgressSeries.forecastBands($0, lastDay: last.day, calendar: calendar) } } ?? [],
            plateauZones: ProgressSeries.plateauZones(sessions, analyzer: analyzer),
            plateau: analyzer.plateauAcrossDays(sessions).status,
            score: analyzer.progressScore(trend, percentile: percentile, trainingYears: trainingYears), today: today
        )
    }
}
