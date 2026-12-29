import Foundation
import StrengthKit
import SwiftData

public enum ScoreUnavailable: Error, Sendable, Equatable {
    case noProfile, noBodyweight, noModel
}

public enum ScoreOutcome: Sendable, Equatable {
    case ready(ScoreOverview)
    case unavailable(ScoreUnavailable)
}

/// What triggered a recalculation.
public enum ScoreTrigger: Sendable, Equatable {
    /// A workout finished or history changed: only these catalog exercises changed.
    case exercises(Set<String>)
    /// Weight, profile, reference group or model version changed: everything.
    case everything
}

/// Keeps scores current and writes `ScoreSnapshot`s (P064). All reads and writes use fresh `ModelContext`s on this
/// actor, so the UI never waits for scoring. Incremental runs recompute only the affected exercises and re-aggregate
/// the muscle and overall scores from the cached evaluations; the result equals a full recalculation.
public actor ScoreService {
    /// A snapshot is written when the score moved by at least this much, the model changed, or the last one is a week old.
    public static let meaningfulChange = 0.5
    public static let snapshotIntervalDays = 7
    public static let backfillWeeks = 104

    private let modelContainer: ModelContainer
    private let scoringModel: @Sendable () async -> ScoringModel?
    private let clock: @Sendable () -> Date
    private let calendar: Calendar
    private var cache: [CacheKey: Cached] = [:]

    private struct CacheKey: Hashable {
        var userId: UUID
        var population: ReferencePopulation
    }

    private let confirmedSets: @Sendable (UUID) -> ConfirmedSets

    private struct Cached {
        var asOfDay: Int
        var modelVersion: String
        var user: ScoringUser
        var overview: ScoreOverview
        var sets: [String: [ScoredSet]]
        /// False when the entry came from `overview` (no snapshots written): the next `refresh` must still publish it.
        var persisted: Bool
    }

    public init(
        modelContainer: ModelContainer, scoringModel: @escaping @Sendable () async -> ScoringModel?,
        clock: @escaping @Sendable () -> Date = { Date() }, calendar: Calendar = .current,
        confirmedSets: @escaping @Sendable (UUID) -> ConfirmedSets = { _ in ConfirmedSets() }
    ) {
        self.confirmedSets = confirmedSets
        self.modelContainer = modelContainer
        self.scoringModel = scoringModel
        self.clock = clock
        self.calendar = calendar
    }

    // MARK: Public API

    /// The reference group the user picked in settings (gym by default).
    public func preferredPopulation(userId: UUID) -> ReferencePopulation {
        let context = ModelContext(modelContainer)
        let settings = try? context.fetch(UserSettings.syncDescriptor(.user(userId))).first
        return settings?.referenceGroup == .general ? .general : .gym
    }

    /// Current scores of one reference group, computed if not cached. No snapshots are written.
    public func overview(userId: UUID, population: ReferencePopulation? = nil) async -> ScoreOutcome {
        let group = population ?? preferredPopulation(userId: userId)
        // Reads the history once; when nothing score-relevant changed since the cached run, the cached overview is the
        // exact result of a fresh computation (same sets, model, user and day), so the evaluation is skipped.
        let loaded = try? loadSets(userId: userId, exerciseIds: nil)
        if let loaded, let scoring = await scoringModel(), case .success(let user) = scoringUser(userId: userId, on: clock()),
           let cached = cache[CacheKey(userId: userId, population: group)],
           cached.asOfDay == ScoreCalculator.dayNumber(clock(), calendar: calendar), cached.modelVersion == scoring.version,
           cached.user == user, cached.sets == loaded {
            return .ready(cached.overview)
        }
        return await compute(userId: userId, population: group, trigger: .everything, persist: false, preloaded: loaded)
    }

    /// The overview of the preferred reference group together with the finished sets it was computed from, from a
    /// single read of the history (the insight detectors need both).
    func overviewWithSets(userId: UUID) async -> (overview: ScoreOverview, sets: [String: [ScoredSet]])? {
        let group = preferredPopulation(userId: userId)
        guard case .ready(let overview) = await overview(userId: userId, population: group),
              let sets = cache[CacheKey(userId: userId, population: group)]?.sets else { return nil }
        return (overview, sets)
    }

    /// Recomputes after a change and stores snapshots. Returns the new overview of the preferred reference group.
    @discardableResult
    public func recalculate(userId: UUID, trigger: ScoreTrigger) async -> ScoreOutcome {
        await compute(userId: userId, population: preferredPopulation(userId: userId), trigger: trigger, persist: true)
    }

    /// One exercise under any reference group, straight from the history (instant group switcher, no storage).
    public func evaluation(userId: UUID, exerciseId: String, population: ReferencePopulation) async -> ExerciseEvaluation? {
        guard let model = await scoringModel(), case .success(let user) = scoringUser(userId: userId, on: clock()) else { return nil }
        let id = ScoreCalculator.scoringId(exerciseId)
        let sets = (try? loadSets(userId: userId, exerciseIds: [id])) ?? [:]
        return ScoreCalculator.evaluate(
            id, sets: sets[id] ?? [], model: model.model, user: user, population: population, asOfDay: ScoreCalculator.dayNumber(clock(), calendar: calendar)
        )
    }

    public func bodyweight(userId: UUID) -> BodyweightStatus? {
        let context = ModelContext(modelContainer)
        return bodyweightStatus(context: context, userId: userId, now: clock())
    }

    /// Score series of one scope/key for charts, oldest first.
    public func history(userId: UUID, scope: SnapshotScope, key: String, population: ReferencePopulation) -> [(date: Date, score: Double)] {
        let context = ModelContext(modelContainer)
        let scopeRaw = scope.rawValue, group = population.rawValue
        let descriptor = FetchDescriptor<ScoreSnapshot>(
            predicate: #Predicate {
                $0.userId == userId && $0.deletedAt == nil && $0.scopeRaw == scopeRaw && $0.key == key && $0.referenceGroupRaw == group
            },
            sortBy: [SortDescriptor(\.date)]
        )
        return ((try? context.fetch(descriptor)) ?? []).map { ($0.date, $0.score) }
    }

    /// First install: weekly snapshots for the existing history. No-op when snapshots already exist.
    public func backfillIfNeeded(userId: UUID) async {
        var probe = ScoreSnapshot.syncDescriptor(.user(userId))
        probe.fetchLimit = 1
        guard (try? ModelContext(modelContainer).fetch(probe))?.isEmpty ?? true else { return }
        await backfill(userId: userId)
    }

    /// The past itself changed (an import, or one taken back): the score over time is worked out anew, so it shows the
    /// months that were just added instead of a jump on the day of the import. Every day that had a score keeps one, in
    /// each reference group it was shown for; days further back than the rebuild reaches stay as they are.
    public func rebuildHistory(userId: UUID) async {
        let context = ModelContext(modelContainer)
        guard await scoringModel() != nil, profileFacts(context: context, userId: userId) != nil,
              bodyweightStatus(context: context, userId: userId, now: clock()) != nil else { return }
        let now = clock()
        let firstDay = ScoreCalculator.dayNumber(now, calendar: calendar) - Self.backfillWeeks * 7
        var days: [String: Set<Int>] = [:]
        for snapshot in (try? context.fetch(ScoreSnapshot.syncDescriptor(.user(userId)))) ?? [] where snapshot.deletedAt == nil {
            let day = ScoreCalculator.dayNumber(snapshot.date, calendar: calendar)
            guard day >= firstDay else { continue }
            days[snapshot.referenceGroupRaw, default: []].insert(day)
            snapshot.markDeleted(at: now)
        }
        try? context.save()
        let preferred = preferredPopulation(userId: userId)
        for population in Set(days.keys.compactMap(ReferencePopulation.init(rawValue:))).union([preferred]) {
            await backfill(userId: userId, population: population, keeping: days[population.rawValue] ?? [])
        }
    }

    /// A newer model measures with another ruler: the scores an older one left behind are worked out again, else the new
    /// ruler would read as progress ("+13 points in 30 days"). Every day keeps its row, in each reference group;
    /// days further back than the rebuild reaches stay as they are. Only for a device that has all of the user's workouts.
    /// Rows of a newer model (another device that is ahead) are left alone. Returns whether anything was worked out again.
    @discardableResult
    public func rescoreHistoryOfOlderModels(userId: UUID) async -> Bool {
        guard let scoring = await scoringModel(), let current = SemanticVersion(scoring.version) else { return false }
        let context = ModelContext(modelContainer)
        let firstDay = ScoreCalculator.dayNumber(clock(), calendar: calendar) - Self.backfillWeeks * 7
        let start = date(ofDay: firstDay), version = scoring.version
        func outdated(_ context: ModelContext) -> [ScoreSnapshot] {
            let rows = (try? context.fetch(FetchDescriptor<ScoreSnapshot>(
                predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil && $0.date >= start && $0.modelVersion != version }
            ))) ?? []
            return rows.filter { (SemanticVersion($0.modelVersion) ?? .zero) < current }
        }
        let rows = outdated(context)
        guard !rows.isEmpty, profileFacts(context: context, userId: userId) != nil,
              bodyweightStatus(context: context, userId: userId, now: clock()) != nil,
              let sets = try? loadSets(userId: userId, exerciseIds: nil), !sets.isEmpty else { return false }
        var days: [String: Set<Int>] = [:]
        for row in rows { days[row.referenceGroupRaw, default: []].insert(ScoreCalculator.dayNumber(row.date, calendar: calendar)) }
        for (group, days) in days {
            guard let population = ReferencePopulation(rawValue: group) else { continue }
            await backfill(userId: userId, population: population, keeping: days, addsWeeks: false)
        }
        // What the workouts of today no longer give a score for (a deleted exercise) has no place on the new ruler.
        let after = ModelContext(modelContainer)
        for row in outdated(after) { row.markDeleted(at: clock()) }
        try? after.save()
        return true
    }

    private func backfill(
        userId: UUID, population: ReferencePopulation? = nil, keeping kept: Set<Int> = [], addsWeeks: Bool = true
    ) async {
        let context = ModelContext(modelContainer)
        guard let model = await scoringModel() else { return }
        let population = population ?? preferredPopulation(userId: userId)
        guard let sets = try? loadSets(userId: userId, exerciseIds: nil), !sets.isEmpty else { return }
        let firstDay = sets.values.flatMap { $0 }.map(\.set.day).min() ?? 0
        let today = ScoreCalculator.dayNumber(clock(), calendar: calendar)
        let startDay = max(firstDay, today - Self.backfillWeeks * 7)
        var day = today
        var days: [Int] = []
        while addsWeeks, day >= startDay {
            days.append(day)
            day -= Self.snapshotIntervalDays
        }
        let weights = weighIns(context: context, userId: userId)
        guard let profile = profileFacts(context: context, userId: userId), !weights.isEmpty else { return }
        for asOf in kept.filter({ $0 >= startDay && $0 <= today }).union(days).sorted() {
            let date = date(ofDay: asOf)
            let user = ScoringUser(sex: profile.sex, age: Double(max(1, ScoreCalculator.age(birthDate: profile.birthDate, on: date,
                calendar: calendar))), bodyweightKg: Self.weight(on: asOf, in: weights))
            let visible = sets.mapValues { $0.filter { $0.set.day <= asOf } }.filter { !$0.value.isEmpty }
            let overview = ScoreCalculator.compute(sets: visible, scoring: model, user: user, population: population, asOfDay: asOf)
            store(overview, userId: userId, date: date, context: context, force: true)
        }
        try? context.save()
    }

    /// Drops cached results (sign-out, account switch).
    public func reset() { cache = [:] }

    // MARK: Computation

    /// Looks for score-relevant changes (history, weight, profile, settings, model version) since the last run and
    /// recomputes what they touch. nil when nothing changed. Cheap to call after every local save: it loads the
    /// finished sets once and diffs them per exercise.
    @discardableResult
    public func refresh(userId: UUID) async -> ScoreOutcome? {
        guard let loaded = try? loadSets(userId: userId, exerciseIds: nil) else { return nil }
        let population = preferredPopulation(userId: userId)
        guard let scoring = await scoringModel() else { return nil }
        if case .success(let user) = scoringUser(userId: userId, on: clock()),
           let cached = cache[CacheKey(userId: userId, population: population)],
           cached.asOfDay == ScoreCalculator.dayNumber(clock(), calendar: calendar), cached.modelVersion == scoring.version,
           cached.user == user {
            let changed = Set(loaded.keys).union(cached.sets.keys).filter { loaded[$0] != cached.sets[$0] }
            if changed.isEmpty {
                // `overview(persist: false)` may have refreshed the cache first; its result still has to be stored and published.
                guard !cached.persisted else { return nil }
                let context = ModelContext(modelContainer)
                store(cached.overview, userId: userId, date: date(ofDay: cached.asOfDay), context: context, force: false)
                try? context.save()
                cache[CacheKey(userId: userId, population: population)]?.persisted = true
                return .ready(cached.overview)
            }
            return await compute(userId: userId, population: population, trigger: .exercises(changed), persist: true, preloaded: loaded)
        }
        return await compute(userId: userId, population: population, trigger: .everything, persist: true, preloaded: loaded)
    }

    private func compute(
        userId: UUID, population: ReferencePopulation, trigger: ScoreTrigger, persist: Bool, preloaded: [String: [ScoredSet]]? = nil
    ) async -> ScoreOutcome {
        guard let scoring = await scoringModel() else { return .unavailable(.noModel) }
        let now = clock()
        let user: ScoringUser
        switch scoringUser(userId: userId, on: now) {
        case .failure(let reason): return .unavailable(reason)
        case .success(let value): user = value
        }
        let today = ScoreCalculator.dayNumber(now, calendar: calendar)
        let key = CacheKey(userId: userId, population: population)
        var evaluations: [String: ExerciseEvaluation]
        var allSets: [String: [ScoredSet]]
        let recompute: Set<String>
        do {
            if case .exercises(let changed) = trigger, let cached = cache[key], cached.asOfDay == today,
               cached.modelVersion == scoring.version, cached.user == user {
                let ids = Set(changed.map(ScoreCalculator.scoringId))
                let fresh = try preloaded ?? loadSets(userId: userId, exerciseIds: ids)
                allSets = cached.sets
                for id in ids { allSets[id] = fresh[id] }
                evaluations = cached.overview.exercises
                for id in ids { evaluations[id] = nil }
                recompute = ids
            } else {
                allSets = try preloaded ?? loadSets(userId: userId, exerciseIds: nil)
                evaluations = [:]
                recompute = Set(allSets.keys)
            }
        } catch {
            return .unavailable(.noProfile)
        }
        for id in recompute {
            guard let exerciseSets = allSets[id] else { continue }
            if let value = ScoreCalculator.evaluate(id, sets: exerciseSets, model: scoring.model, user: user, population: population, asOfDay: today) {
                evaluations[id] = value
            }
        }
        let overview = ScoreCalculator.overview(
            evaluations: evaluations, model: scoring.model, version: scoring.version, population: population, asOfDay: today
        )
        cache[key] = Cached(asOfDay: today, modelVersion: scoring.version, user: user, overview: overview, sets: allSets, persisted: persist)
        if persist {
            let context = ModelContext(modelContainer)
            store(overview, userId: userId, date: date(ofDay: today), context: context, force: false)
            try? context.save()
        }
        return .ready(overview)
    }

    // MARK: Snapshots

    private struct SnapshotItem {
        var scope: SnapshotScope
        var key: String
        var score: Double
        var z: Double
        var confidence: ScoreConfidence
    }

    private func store(_ overview: ScoreOverview, userId: UUID, date: Date, context: ModelContext, force: Bool) {
        let group = overview.population.rawValue
        var items: [SnapshotItem] = overview.exercises.map {
            SnapshotItem(scope: .exercise, key: $0.key, score: $0.value.score.score, z: $0.value.score.z, confidence: $0.value.score.confidence)
        }
        items += overview.muscles.map {
            SnapshotItem(scope: .muscle, key: $0.key, score: $0.value.score, z: $0.value.z, confidence: $0.value.confidence)
        }
        if let overall = overview.overall {
            items.append(SnapshotItem(scope: .overall, key: "overall", score: overall.score, z: overall.z, confidence: overall.confidence))
        }
        let now = clock()
        // One fetch for the day's rows instead of one per item.
        let dayStart = calendar.startOfDay(for: date)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart.addingTimeInterval(86_400)
        let day = (try? context.fetch(FetchDescriptor<ScoreSnapshot>(
            predicate: #Predicate { $0.userId == userId && $0.date >= dayStart && $0.date < dayEnd }
        ))) ?? []
        let existingById = Dictionary(day.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for item in items.sorted(by: { ($0.scope.rawValue, $0.key) < ($1.scope.rawValue, $1.key) }) {
            let (scope, key, score, z, confidence) = (item.scope, item.key, item.score, item.z, item.confidence)
            let id = ScoreSnapshot.id(userId: userId, scope: scope.rawValue, key: key, referenceGroup: group, date: date)
            if let existing = existingById[id] {
                guard existing.score != score || existing.modelVersion != overview.modelVersion || existing.deletedAt != nil else { continue }
                existing.score = score
                existing.z = z
                existing.confidenceRaw = confidence.rawValue
                existing.modelVersion = overview.modelVersion
                existing.deletedAt = nil
                existing.markPending(at: now)
            } else if force || isMeaningful(
                score: score, version: overview.modelVersion, before: date, userId: userId, scope: scope, key: key, group: group, context: context
            ) {
                context.insert(
                    ScoreSnapshot(
                        userId: userId, scope: scope, key: key, referenceGroup: group, score: score, z: z,
                        confidence: confidence.rawValue, modelVersion: overview.modelVersion, date: date, now: now
                    )
                )
            }
        }
    }

    private func isMeaningful(
        score: Double, version: String, before date: Date, userId: UUID, scope: SnapshotScope, key: String, group: String, context: ModelContext
    ) -> Bool {
        let scopeRaw = scope.rawValue
        var descriptor = FetchDescriptor<ScoreSnapshot>(
            predicate: #Predicate {
                $0.userId == userId && $0.deletedAt == nil && $0.scopeRaw == scopeRaw && $0.key == key
                    && $0.referenceGroupRaw == group && $0.date < date
            },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        guard let last = (try? context.fetch(descriptor))?.first else { return true }
        let days = calendar.dateComponents([.day], from: last.date, to: date).day ?? 0
        return abs(last.score - score) >= Self.meaningfulChange || last.modelVersion != version || days >= Self.snapshotIntervalDays
    }

    private func date(ofDay day: Int) -> Date { ScoreCalculator.date(ofDay: day, calendar: calendar) }

    // MARK: Inputs (shared with `ExerciseInsight`)

    func currentScoringModel() async -> ScoringModel? { await scoringModel() }
    func currentDate() -> Date { clock() }
    var currentCalendar: Calendar { calendar }
    func currentUser(userId: UUID) -> Result<ScoringUser, ScoreUnavailable> { scoringUser(userId: userId, on: clock()) }
    func loadScoredSets(userId: UUID, exerciseIds: Set<String>?) throws -> [String: [ScoredSet]] {
        try loadSets(userId: userId, exerciseIds: exerciseIds)
    }

    /// The anonymous monthly summary for one finished month (P093); nil when there is nothing worth contributing.
    public func contributionSummary(
        userId: UUID, key: UUID, month: (label: String, firstDay: Int, lastDay: Int)
    ) async -> ContributionPayload? {
        guard let scoring = await scoringModel(), let sets = try? loadSets(userId: userId, exerciseIds: nil) else { return nil }
        let context = ModelContext(modelContainer)
        guard let profile = try? context.fetch(UserProfile.syncDescriptor(.user(userId))).first(where: { $0.deletedAt == nil }),
              let weight = bodyweightStatus(context: context, userId: userId, now: clock()) else { return nil }
        let inputs = ContributionInputs(
            sex: profile.sex, birthDate: profile.birthDate, heightCm: profile.heightCm, bodyweightKg: weight.weightKg,
            experience: profile.experience, weeklyFrequency: profile.weeklyFrequency
        )
        return ContributionSummary.build(key: key, inputs: inputs, sets: sets, model: scoring, month: month, calendar: calendar)
    }

    private struct ProfileFacts {
        var sex: ModelSex?
        var birthDate: Date
    }

    private func profileFacts(context: ModelContext, userId: UUID) -> ProfileFacts? {
        guard let profile = try? context.fetch(UserProfile.syncDescriptor(.user(userId))).first(where: { $0.deletedAt == nil }) else { return nil }
        let sex: ModelSex? = switch profile.sex {
        case .male: .male
        case .female: .female
        case .unspecified: nil
        }
        return ProfileFacts(sex: sex, birthDate: profile.birthDate)
    }

    /// Every weigh-in, oldest first.
    private func weighIns(context: ModelContext, userId: UUID) -> [(day: Int, kg: Double)] {
        let rows = (try? context.fetch(FetchDescriptor<BodyMeasurement>(
            predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil }, sortBy: [SortDescriptor(\.date)]
        ))) ?? []
        return rows.map { (ScoreCalculator.dayNumber($0.date, calendar: calendar), $0.weightKg) }
    }

    /// Body weight as it was known on a day; before the first weigh-in, that one.
    private static func weight(on day: Int, in weighIns: [(day: Int, kg: Double)]) -> Double {
        (weighIns.last { $0.day <= day } ?? weighIns[0]).kg
    }

    private func bodyweightStatus(context: ModelContext, userId: UUID, now: Date) -> BodyweightStatus? {
        var descriptor = FetchDescriptor<BodyMeasurement>(
            predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil }, sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        guard let latest = (try? context.fetch(descriptor))?.first else { return nil }
        return BodyweightStatus(weightKg: latest.weightKg, measuredAt: latest.date, now: now, calendar: calendar)
    }

    private func scoringUser(userId: UUID, on date: Date) -> Result<ScoringUser, ScoreUnavailable> {
        let context = ModelContext(modelContainer)
        guard let profile = profileFacts(context: context, userId: userId) else { return .failure(.noProfile) }
        guard let weight = bodyweightStatus(context: context, userId: userId, now: date) else { return .failure(.noBodyweight) }
        let age = ScoreCalculator.age(birthDate: profile.birthDate, on: date, calendar: calendar)
        guard age > 0 else { return .failure(.noProfile) }
        return .success(ScoringUser(sex: profile.sex, age: Double(age), bodyweightKg: weight.weightKg))
    }

    /// The 16 bytes of a UUID as two big-endian integers: their order equals the order of `uuidString`.
    private static func sortKey(_ id: UUID) -> (UInt64, UInt64) {
        let b = id.uuid
        let high = UInt64(b.0) << 56 | UInt64(b.1) << 48 | UInt64(b.2) << 40 | UInt64(b.3) << 32
            | UInt64(b.4) << 24 | UInt64(b.5) << 16 | UInt64(b.6) << 8 | UInt64(b.7)
        let low = UInt64(b.8) << 56 | UInt64(b.9) << 48 | UInt64(b.10) << 40 | UInt64(b.11) << 32
            | UInt64(b.12) << 24 | UInt64(b.13) << 16 | UInt64(b.14) << 8 | UInt64(b.15)
        return (high, low)
    }

    /// Completed, non-deleted working and warm-up sets of finished workouts, grouped by scored exercise id.
    /// `exerciseIds == nil` loads the whole history.
    private func loadSets(userId: UUID, exerciseIds: Set<String>?) throws -> [String: [ScoredSet]] {
        let context = ModelContext(modelContainer)
        let sourceIds = exerciseIds.map { Set($0.flatMap(ScoreCalculator.sourceIds(of:))) }
        let exercises = try context.fetch(
            FetchDescriptor<WorkoutExercise>(predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil && $0.exerciseId != nil })
        ).filter { row in row.exerciseId.map { sourceIds?.contains($0) ?? true } ?? false }
        guard !exercises.isEmpty else { return [:] }
        let workoutIds = Set(exercises.map(\.workoutId))
        let workouts = try context.fetch(
            FetchDescriptor<Workout>(predicate: #Predicate { workoutIds.contains($0.id) && $0.deletedAt == nil && $0.endedAt != nil })
        )
        let starts = Dictionary(uniqueKeysWithValues: workouts.map { ($0.id, $0.startedAt) })
        let told = Set(workouts.filter { $0.sourceRaw == WorkoutSource.onboarding.rawValue }.map(\.id))
        let confirmed = confirmedSets(userId)
        let live = exercises.filter { starts[$0.workoutId] != nil }
        let rowIds = Set(live.map(\.id))
        // The whole history reads the user's sets directly (one indexed-by-user scan) instead of binding thousands of
        // row ids; the `parents` lookup below drops sets of rows that are not part of the result either way.
        let setFetch = exerciseIds == nil
            ? FetchDescriptor<SetEntry>(predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil && $0.isCompleted })
            : FetchDescriptor<SetEntry>(predicate: #Predicate { rowIds.contains($0.workoutExerciseId) && $0.deletedAt == nil && $0.isCompleted })
        let entries = try context.fetch(setFetch)
        let parents = Dictionary(uniqueKeysWithValues: live.map { ($0.id, $0) })
        // Every property of a SwiftData model is read once, into plain values; sorting and building then work on those.
        // The order is by the row id's canonical (upper-case hex) string, then position: comparing the 16 id bytes
        // big-endian gives exactly that order without creating strings.
        struct Row {
            var high: UInt64, low: UInt64, position: Int
            var id: UUID, rowId: UUID, reps: Int, weightKg: Double, rir: Int?, isWarmup: Bool
        }
        var rows: [Row] = []
        rows.reserveCapacity(entries.count)
        for entry in entries {
            let rowId = entry.workoutExerciseId
            guard parents[rowId] != nil, entry.reps >= 1, entry.weightKg >= 0 else { continue }
            let (high, low) = Self.sortKey(rowId)
            rows.append(Row(
                high: high, low: low, position: entry.position, id: entry.id, rowId: rowId, reps: entry.reps,
                weightKg: entry.weightKg, rir: entry.rir, isWarmup: entry.setType == .warmup
            ))
        }
        rows.sort { ($0.high, $0.low, $0.position) < ($1.high, $1.low, $1.position) }
        var days: [UUID: Int] = [:]
        var out: [String: [ScoredSet]] = [:]
        for row in rows {
            guard let parent = parents[row.rowId], let started = starts[parent.workoutId], let rawId = parent.exerciseId else { continue }
            let day: Int
            if let known = days[parent.workoutId] { day = known } else {
                day = ScoreCalculator.dayNumber(started, calendar: calendar)
                days[parent.workoutId] = day
            }
            let set = ScoringSet(
                day: day, weightKg: row.weightKg, reps: row.reps, rir: row.rir.map(Double.init), isWarmup: row.isWarmup,
                confirmed: confirmed.contains(row.id, weightKg: row.weightKg, reps: row.reps)
            )
            out[ScoreCalculator.scoringId(rawId), default: []].append(ScoredSet(setId: row.id, set: set, isTold: told.contains(parent.workoutId)))
        }
        return out
    }
}
