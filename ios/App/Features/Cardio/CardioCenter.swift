import DataKit
import DesignSystem
import Foundation
import Observation

/// A cardio session that is going on now. Only its start is kept, so it goes on while the app is closed.
struct RunningCardio: Codable, Equatable {
    let kind: CardioKind
    let startedAt: Date
    var workoutId: UUID?

    /// Whole minutes until `now`, inside what can be logged.
    func minutes(now: Date) -> Int {
        let minutes = Int((now.timeIntervalSince(startedAt) / 60).rounded())
        return min(max(minutes, CardioInput.minutesRange.lowerBound), CardioInput.minutesRange.upperBound)
    }
}

/// The user's cardio: what was logged, the week so far and the session going on. Logged only, never scored
/// (docs/00-KARARLAR.md, 17): it changes no score, streak or calorie target.
@MainActor
@Observable
final class CardioCenter {
    struct Source {
        let userId: UUID
        let diary: any DiaryRepository
        let health: any HealthService
        let weightKg: Double?
        let usesMiles: Bool
    }

    /// Newest first.
    private(set) var sessions: [CardioSession] = []
    private(set) var running: RunningCardio?
    /// Minutes a week the user aims for; WHO's 150 until they choose their own. Kept on the device, like the lift goals.
    private(set) var weeklyGoal = CardioMath.weeklyGoalMinutes
    private(set) var weightKg: Double?
    private(set) var usesMiles = false
    private(set) var isLoaded = false

    /// Who is signed in and where their data is; asked again on every load.
    @ObservationIgnored var source: (() async -> Source?)?
    @ObservationIgnored private var current: Source?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let calendar: Calendar

    init(defaults: UserDefaults = .device, calendar: Calendar = .current, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.calendar = calendar
        self.now = now
    }

    // MARK: Reading

    func load() async {
        let found = await source?()
        if found?.userId != current?.userId { sessions = [] }
        current = found
        guard let found else {
            running = nil
            weeklyGoal = CardioMath.weeklyGoalMinutes
            isLoaded = false
            return
        }
        weightKg = found.weightKg
        usesMiles = found.usesMiles
        running = defaults.data(forKey: Self.runningKey(found.userId)).flatMap { try? JSONDecoder().decode(RunningCardio.self, from: $0) }
        let goal = defaults.integer(forKey: Self.goalKey(found.userId))
        weeklyGoal = goal > 0 ? goal : CardioMath.weeklyGoalMinutes
        await reload(found)
        isLoaded = true
    }

    private func reload(_ source: Source) async {
        guard let logs = try? await source.diary.logs(userId: source.userId, kinds: [.activity], from: .distantPast, to: .distantFuture),
              current?.userId == source.userId else { return }
        sessions = logs.compactMap(CardioSession.init).sorted { $0.input.startedAt > $1.input.startedAt }
    }

    func sessions(in range: Range<Date>) -> [CardioSession] { sessions.filter { range.contains($0.input.startedAt) } }

    /// Monday to Sunday, as everywhere in the app.
    var thisWeek: [CardioSession] {
        let week = WeekPeriod.containing(now(), calendar: calendar)
        return sessions(in: week.start..<week.end)
    }

    /// Minutes toward the goal on each day of this week, Monday first.
    var minutesThisWeek: [Int] {
        let start = WeekPeriod.containing(now(), calendar: calendar).startDay
        var days = Array(repeating: 0, count: 7)
        for session in thisWeek {
            let day = ScoreCalculator.dayNumber(session.input.startedAt, calendar: calendar) - start
            if days.indices.contains(day) { days[day] += CardioMath.goalMinutes([session.input]) }
        }
        return days
    }

    /// Minutes toward the goal and energy of the last `count` weeks, oldest first; this week is the last one.
    func weeks(_ count: Int) -> [(minutes: Int, kcal: Int)] {
        let newest = WeekPeriod.containing(now(), calendar: calendar).startDay
        var weeks = Array(repeating: (minutes: 0, kcal: 0), count: count)
        for session in sessions {
            let start = WeekPeriod.containing(session.input.startedAt, calendar: calendar).startDay
            let index = count - 1 - (newest - start) / 7
            guard weeks.indices.contains(index) else { continue }
            weeks[index].minutes += CardioMath.goalMinutes([session.input])
            weeks[index].kcal += session.kcal ?? 0
        }
        return weeks
    }

    /// The sessions month by month, newest first.
    var months: [(start: Date, sessions: [CardioSession])] {
        Dictionary(grouping: sessions) { calendar.dateInterval(of: .month, for: $0.input.startedAt)?.start ?? $0.input.startedAt }
            .sorted { $0.key > $1.key }
            .map { (start: $0.key, sessions: $0.value) }
    }

    /// The kind to offer first: the last one, or a walk, which asks the least after lifting.
    var usualKind: CardioKind { sessions.first?.input.kind ?? .walk }

    // MARK: Weekly goal

    static let goalStep = 10
    static let goalRange = 10...600

    func setWeeklyGoal(_ minutes: Int) {
        guard let current else { return }
        weeklyGoal = min(max(minutes, Self.goalRange.lowerBound), Self.goalRange.upperBound)
        defaults.set(weeklyGoal, forKey: Self.goalKey(current.userId))
    }

    private static func goalKey(_ userId: UUID) -> String { "cardio.goal.\(userId.uuidString)" }

    // MARK: Going on now

    func start(_ kind: CardioKind, workoutId: UUID? = nil) {
        setRunning(RunningCardio(kind: kind, startedAt: now(), workoutId: workoutId))
    }

    func discardRunning() { setRunning(nil) }

    private func setRunning(_ next: RunningCardio?) {
        guard let current else { return }
        running = next
        defaults.set(next.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.runningKey(current.userId))
    }

    private static func runningKey(_ userId: UUID) -> String { "cardio.running.\(userId.uuidString)" }

    // MARK: Writing

    /// Adds a session, or changes the one with `id`. False when it could not be saved.
    func save(_ input: CardioInput, id: UUID? = nil) async -> Bool {
        guard let current, input.isValid else { return false }
        let known = sessions.first { $0.id == id }?.kcal
        let log = input.log(weightKg: weightKg, fallbackKcal: Double(known ?? 0))
        do {
            let saved = if let id {
                try await current.diary.update(id: id, with: log)
            } else {
                try await current.diary.add(log, userId: current.userId)
            }
            await reload(current)
            // Mirrored like a workout; Health refusing it never blocks the log.
            await current.health.saveCardio(id: saved.id, input: input, version: Int(saved.updatedAt.timeIntervalSince1970))
            return true
        } catch {
            return false
        }
    }

    func delete(_ id: UUID) async -> Bool {
        guard let current else { return false }
        do { try await current.diary.delete(id: id) } catch { return false }
        Haptics.play(HapticMoment.removed)
        await reload(current)
        await current.health.deleteCardio(id: id)
        return true
    }
}

extension AppContainer {
    /// Reads the cardio of whoever is signed in; safe to call from every page that shows it.
    func loadCardio() async {
        if cardio.source == nil {
            cardio.source = { [weak self] in
                guard let self, let modelContainer, let user = await currentUser() else { return nil }
                let profile = try? await SwiftDataProfileRepository(modelContainer: modelContainer).profile(userId: user.id)?.input
                let latest = try? await SwiftDataMeasurementRepository(modelContainer: modelContainer).latest(userId: user.id)
                return CardioCenter.Source(
                    userId: user.id, diary: SwiftDataDiaryRepository(modelContainer: modelContainer), health: health,
                    weightKg: latest?.input.weightKg, usesMiles: profile?.unitSystem == .imperial
                )
            }
        }
        await cardio.load()
    }
}
