import DataKit
import DesignSystem
import Foundation
import Observation
import StrengthKit

/// State of the Analysis tab's muscle views (P066): a front/back heat map in two modes, and the same data as a list.
@MainActor
@Observable
final class MuscleAnalysisModel {
    enum Mode: String, CaseIterable, Identifiable {
        case score, load
        var id: String { rawValue }
    }

    struct Row: Identifiable, Equatable {
        let muscle: Muscle
        /// nil = no scored exercise trains this muscle yet.
        let score: Double?
        /// Weighted sets in the last 7 days.
        let sets: Double
        /// Score change over the last 4 weeks.
        let change: Double?
        let isWeak: Bool
        var id: Muscle { muscle }
    }

    private(set) var isLoading = true
    private(set) var rows: [Row] = []
    private(set) var unavailable: ScoreUnavailable?
    /// The overall strength score, when there is one.
    private(set) var overall: Double?
    /// The overall score day by day over the last three months.
    private(set) var overallCurve: [ScorePoint] = []
    /// How far it moved in 30 days.
    private(set) var overallChange: Double?
    /// Which muscles still rest, and until when.
    private(set) var recovery: RecoveryReport = .empty
    var mode: Mode = .score

    let userId: UUID
    @ObservationIgnored private let center: ScoreCenter
    @ObservationIgnored private let stats: TrainingStats

    init(userId: UUID, center: ScoreCenter, stats: TrainingStats) {
        self.userId = userId
        self.center = center
        self.stats = stats
    }

    func load() async {
        let report = await stats.muscleReport(userId: userId)
        let population = center.overview?.population ?? .gym
        let changes = await stats.muscleChanges(userId: userId, population: population)
        // Awaited before anything is shown: the page would call a trained account empty for a moment.
        let rest = await stats.recovery(userId: userId)
        let curve = await center.service.history(userId: userId, scope: .overall, key: "overall", population: population)
            .map { ScorePoint(date: $0.date, score: $0.score) }
        rows = Self.rows(overview: center.overview, report: report, changes: changes)
        unavailable = center.overview == nil ? center.unavailable : nil
        overall = center.overview?.overall?.score
        overallCurve = Self.lately(curve, now: Date())
        overallChange = ScoreTrend.change(curve, current: overall, now: Date(), days: 30)
        recovery = rest
        isLoading = false
    }

    /// The points of the last three months.
    nonisolated static func lately(_ curve: [ScorePoint], now: Date, days: Int = 90, calendar: Calendar = .current) -> [ScorePoint] {
        guard let start = calendar.date(byAdding: .day, value: -days, to: now) else { return curve }
        return curve.filter { $0.date >= start }
    }

    /// All 17 muscles. The weakest three are flagged once more than three muscles have a score.
    nonisolated static func rows(overview: ScoreOverview?, report: MuscleReport, changes: [String: Double]) -> [Row] {
        let scores = (overview?.muscles ?? [:]).mapValues(\.score)
        let weak = Set(MuscleRanking.weakest(scores))
        return Muscle.allCases.map { muscle in
            Row(
                muscle: muscle, score: scores[muscle.rawValue], sets: report.last7Days[muscle.rawValue] ?? 0,
                change: changes[muscle.rawValue], isWeak: weak.contains(muscle.rawValue)
            )
        }
    }

    /// Map colors: score / 100 in score mode, share of the busiest muscle in load mode.
    var intensities: [Muscle: Double] {
        switch mode {
        case .score: Dictionary(uniqueKeysWithValues: rows.compactMap { row in row.score.map { (row.muscle, $0 / 100) } })
        case .load: MuscleIntensities.heatmap(Dictionary(uniqueKeysWithValues: rows.map { ($0.muscle, $0.sets) }))
        }
    }

    /// Score mode: each scored muscle's level, which colours it on the figure.
    var levels: [Muscle: ScoreLevel] {
        Dictionary(uniqueKeysWithValues: rows.compactMap { row in row.score.map { (row.muscle, ScoreLevel(score: $0)) } })
    }

    /// Score mode: scored muscles best first, then unscored ones. Load mode: the most neglected first.
    nonisolated static func sorted(_ rows: [Row], mode: Mode) -> [Row] {
        switch mode {
        case .score:
            rows.sorted {
                switch ($0.score, $1.score) {
                case let (lhs?, rhs?): (lhs, $1.muscle.rawValue) > (rhs, $0.muscle.rawValue)
                case (_?, nil): true
                case (nil, _?): false
                case (nil, nil): $0.muscle.rawValue < $1.muscle.rawValue
                }
            }
        case .load:
            rows.sorted { ($0.sets, $0.muscle.rawValue) < ($1.sets, $1.muscle.rawValue) }
        }
    }

    func row(for muscle: Muscle) -> Row? { rows.first { $0.muscle == muscle } }

    /// The two ends of the body, once there are enough scored muscles for it to mean something.
    nonisolated static func extremes(_ rows: [Row]) -> (strongest: Row, weakest: Row)? {
        let scored = sorted(rows.filter { $0.score != nil }, mode: .score)
        guard scored.count > 3, let strongest = scored.first, let weakest = scored.last else { return nil }
        return (strongest, weakest)
    }

    // MARK: Body groups

    /// One of the six body groups (chest, back, shoulders, arms, legs, core) and the muscles in it.
    struct BodyGroup: Identifiable, Equatable {
        let bucket: VolumeBucket
        /// Members in the order of the current mode (`sorted(_:mode:)`).
        let members: [Row]
        var id: VolumeBucket { bucket }
        var scoredCount: Int { members.filter { $0.score != nil }.count }
    }

    var groups: [BodyGroup] { Self.groups(rows, mode: mode) }

    /// The rows folded into the six groups, in the order of `VolumeBucket.allCases`; empty groups are left out.
    nonisolated static func groups(_ rows: [Row], mode: Mode) -> [BodyGroup] {
        VolumeBucket.allCases.compactMap { bucket in
            let members = rows.filter { VolumeBucket.bucket(for: $0.muscle.rawValue) == bucket }
            guard !members.isEmpty else { return nil }
            return BodyGroup(bucket: bucket, members: sorted(members, mode: mode))
        }
    }
}

/// State of one muscle's detail page.
@MainActor
@Observable
final class MuscleDetailModel {
    private(set) var isLoading = true
    private(set) var detail: MuscleDetail?
    private(set) var weeklySets: [Double] = Array(repeating: 0, count: 4)
    private(set) var last7Days = 0.0
    private(set) var change: Double?
    /// Nil without any training: then nothing is said about rest.
    private(set) var recovery: MuscleRecovery?
    private(set) var hasTraining = false
    private(set) var names: [String: String] = [:]
    /// What to do for a muscle nothing trained lately.
    private(set) var suggestions: [InsightActions.Suggestion] = []

    let muscle: Muscle
    let userId: UUID
    @ObservationIgnored private let service: ScoreService
    @ObservationIgnored private let stats: TrainingStats
    @ObservationIgnored private let center: ScoreCenter
    @ObservationIgnored private let nameProvider: @Sendable () async -> [String: String]
    @ObservationIgnored private let suggest: (Muscle) async -> [InsightActions.Suggestion]

    init(
        muscle: Muscle, userId: UUID, service: ScoreService, stats: TrainingStats, center: ScoreCenter,
        names: @escaping @Sendable () async -> [String: String], suggest: @escaping (Muscle) async -> [InsightActions.Suggestion] = { _ in [] }
    ) {
        self.muscle = muscle
        self.userId = userId
        self.service = service
        self.stats = stats
        self.center = center
        nameProvider = names
        self.suggest = suggest
    }

    func load() async {
        names = await nameProvider()
        let report = await stats.muscleReport(userId: userId)
        weeklySets = report.weekly[muscle.rawValue] ?? Array(repeating: 0, count: 4)
        last7Days = report.last7Days[muscle.rawValue] ?? 0
        let population = center.overview?.population ?? .gym
        change = await stats.muscleChanges(userId: userId, population: population)[muscle.rawValue]
        let rest = await stats.recovery(userId: userId)
        recovery = rest.muscles[muscle.rawValue]
        hasTraining = rest.hasTraining
        detail = await service.muscleDetail(userId: userId, muscle: muscle.rawValue)
        suggestions = isRested ? await suggest(muscle) : []
        isLoading = false
    }

    var score: Double? { detail?.score?.score }

    var scoreRevision: Int { center.revision }

    /// Not trained in the four weeks the page shows.
    var isRested: Bool { weeklySets.allSatisfy { $0 == 0 } }

    /// Weeks oldest → newest, labelled by how many weeks ago they ended (3, 2, 1, 0).
    var weeklyBars: [(weeksAgo: Int, sets: Double)] {
        weeklySets.enumerated().map { (weeksAgo: weeklySets.count - 1 - $0.offset, sets: $0.element) }
    }

    func name(of exerciseId: String) -> String { names[exerciseId] ?? exerciseId }
}
