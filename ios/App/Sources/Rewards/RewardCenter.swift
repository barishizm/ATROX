import DataKit
import Foundation
import Observation

/// One thing to celebrate. Shown one after another by the celebration layer, largest moments last.
enum Celebration: Identifiable, Equatable {
    /// The everyday acknowledgement: "+10 XP · meal logged", with any daily goal it just completed.
    case xp(gained: Int, source: XPSource?, goals: [ProgressionChange.Goal], perfectDay: Bool)
    /// The first activity of the day grew the streak.
    case streak(days: Int, week: [StreakWeekDay.Mark])
    /// A new rank. The one authored, full-screen moment.
    case rankUp(rank: Int)

    var id: String {
        switch self {
        case .xp(let gained, let source, let goals, _): "xp-\(gained)-\(source?.rawValue ?? "")-\(goals.map(\.rawValue).joined())"
        case .streak(let days, _): "streak-\(days)"
        case .rankUp(let rank): "rank-\(rank)"
        }
    }

    /// Whether the moment takes the screen (and its touches) until it is tapped away or times out.
    var isFullScreen: Bool {
        if case .rankUp = self { return true }
        return false
    }

    /// XP and nothing else: no goal reached with it.
    var isPlainXP: Bool {
        if case .xp(_, _, let goals, let perfectDay) = self { return goals.isEmpty && !perfectDay }
        return false
    }

    /// How long the moment stays when nobody taps it.
    var duration: Duration {
        switch self {
        case .xp(_, _, let goals, let perfect): .milliseconds(goals.isEmpty && !perfect ? 2200 : 2900)
        case .streak: .milliseconds(3400)
        case .rankUp: .milliseconds(5200)
        }
    }

    /// Two XP toasts in a row as one: the sum, the newer source, every goal either completed.
    static func merging(_ earlier: Celebration?, _ later: Celebration) -> Celebration? {
        guard case .xp(let first, let firstSource, let firstGoals, let firstPerfect)? = earlier,
              case .xp(let second, let secondSource, let secondGoals, let secondPerfect) = later else { return nil }
        return .xp(
            gained: first + second, source: secondSource ?? firstSource,
            goals: firstGoals + secondGoals.filter { !firstGoals.contains($0) }, perfectDay: firstPerfect || secondPerfect
        )
    }

    /// What the moment says in a change, in the order it is shown.
    static func from(_ change: ProgressionChange, week: [StreakWeekDay.Mark]) -> [Celebration] {
        var result: [Celebration] = []
        if change.gainedXP > 0 || !change.goalsCompleted.isEmpty {
            result.append(.xp(gained: change.gainedXP, source: change.mainSource, goals: change.goalsCompleted, perfectDay: change.perfectDay))
        }
        if let days = change.streakExtendedTo { result.append(.streak(days: days, week: week)) }
        if let rank = change.newRank { result.append(.rankUp(rank: rank)) }
        return result
    }
}

/// The XP, rank, streak and daily goals of the signed-in user, and the queue of celebrations.
///
/// Totals are recomputed from history on every refresh, so restores and deletions simply show up. Only a refresh the
/// user caused (`didLog()`) celebrates: a sync, a Health import or the first launch after an update moves the numbers
/// quietly.
@MainActor
@Observable
final class RewardCenter {
    private(set) var snapshot: ProgressionSnapshot = .empty
    private(set) var isLoaded = false
    /// The change the last user action made; the workout summary shows it.
    private(set) var lastChange: ProgressionChange?
    /// The moment on screen now.
    private(set) var current: Celebration?
    /// XP the user's own logs brought since the app started. Counts up only: the badge plays what it has not shown yet.
    private(set) var earnedXP = 0
    /// The last of it went straight to the badge, without a toast.
    private(set) var gainedInPlace = false
    /// The XP badge is on screen with nothing over it: an ordinary gain shows there instead of in a toast that would cover it.
    @ObservationIgnored var showsXPInPlace = false
    /// Off for UI tests and when the user turned celebrations off: totals still update, nothing pops up.
    var celebrationsEnabled: Bool

    @ObservationIgnored private var queue: [Celebration] = []
    @ObservationIgnored private var dismissTask: Task<Void, Never>?
    @ObservationIgnored private var loader: (@Sendable () async -> (ActivityHistory, Double))?
    @ObservationIgnored private var userId: UUID?
    @ObservationIgnored private var refreshing: Task<Void, Never>?
    @ObservationIgnored private let now: @Sendable () -> Date
    @ObservationIgnored private let calendar: Calendar

    init(celebrationsEnabled: Bool = true, calendar: Calendar = .current, now: @escaping @Sendable () -> Date = { Date() }) {
        self.celebrationsEnabled = celebrationsEnabled
        self.calendar = calendar
        self.now = now
    }

    /// Points the center at a user's history. A different user starts from nothing, without celebrating.
    func configure(userId: UUID, load: @escaping @Sendable () async -> (ActivityHistory, Double)) async {
        if self.userId != userId {
            snapshot = .empty
            isLoaded = false
            queue = []
            current = nil
        }
        self.userId = userId
        loader = load
        await refresh(celebrate: false)
    }

    func reset() {
        isHeld = false
        dismissTask?.cancel()
        userId = nil
        loader = nil
        snapshot = .empty
        isLoaded = false
        queue = []
        current = nil
    }

    /// Recomputes quietly (sync, Health, returning to the app).
    func refreshQuietly() async { await refresh(celebrate: false) }

    @ObservationIgnored private var scheduledRecount: Task<Void, Never>?

    /// Something was saved (a deletion, an undo, a sync pull): recount quietly once saves settle. The wait also lets a
    /// log the user made reach `didLog()` first, so this recount never swallows the change it would celebrate.
    func scheduleQuietRefresh() {
        scheduledRecount?.cancel()
        scheduledRecount = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            await self?.refreshQuietly()
        }
    }

    /// The user just logged something: recompute and celebrate what changed.
    func didLog() async { await refresh(celebrate: true) }

    private func refresh(celebrate: Bool) async {
        // Refreshes run one at a time so two quick logs compare against each other, not against the same old state.
        let previous = refreshing
        let task = Task { @MainActor [weak self] in
            await previous?.value
            await self?.performRefresh(celebrate: celebrate)
        }
        refreshing = task
        await task.value
    }

    private func performRefresh(celebrate: Bool) async {
        guard let loader else { return }
        let owner = userId, now = now, calendar = calendar
        // Off the main actor: it walks every meal, glass and workout there is, after each save.
        let next = await Task.detached(priority: .userInitiated) {
            let (history, waterGoal) = await loader()
            return Progression.snapshot(history, waterGoalMl: waterGoal, now: now(), calendar: calendar)
        }.value
        // Signed out or changed account meanwhile: these are somebody else's numbers.
        guard userId == owner else { return }
        let old = snapshot
        let wasLoaded = isLoaded
        snapshot = next
        isLoaded = true
        guard wasLoaded, celebrate else { return }
        let change = ProgressionChange.between(old, next)
        lastChange = change
        guard celebrationsEnabled, !change.isEmpty else { return }
        var moments = Celebration.from(change, week: next.week.map(\.mark))
        gainedInPlace = showsXPInPlace && moments.first?.isPlainXP == true
        if gainedInPlace { moments.removeFirst() }
        earnedXP += change.gainedXP
        enqueue(moments)
    }

    /// The moment on screen lies over the header: the toast at the top, or a rank over everything.
    var coversHeader: Bool {
        switch current {
        case .xp, .rankUp: true
        case .streak, nil: false
        }
    }

    // MARK: Queue

    /// While a screen shows its own reward (the workout summary), moments wait instead of covering it.
    @ObservationIgnored private var isHeld = false

    func hold() { isHeld = true }

    /// Lets the waiting moments play. The summary already counted the XP, so its toast is dropped.
    func release(droppingXP: Bool = true) {
        guard isHeld else { return }
        isHeld = false
        if droppingXP { queue.removeAll { if case .xp = $0 { true } else { false } } }
        if current == nil { advance() }
    }

    func enqueue(_ moments: [Celebration]) {
        for moment in moments {
            // Quick taps (four glasses in a row) add up in one toast instead of queueing four.
            if !isHeld, let merged = Celebration.merging(current, moment) {
                show(merged)
            } else if let merged = Celebration.merging(queue.last, moment) {
                queue[queue.count - 1] = merged
            } else {
                queue.append(moment)
            }
        }
        if current == nil { advance() }
    }

    /// Ends the moment on screen (a tap, or its time ran out) and shows the next one.
    func dismissCurrent() {
        dismissTask?.cancel()
        current = nil
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(260))
            self?.advance()
        }
    }

    private func advance() {
        guard current == nil, !isHeld, !queue.isEmpty else { return }
        show(queue.removeFirst())
    }

    private func show(_ moment: Celebration) {
        current = moment
        dismissTask?.cancel()
        dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: moment.duration)
            guard !Task.isCancelled, self?.current == moment else { return }
            self?.dismissCurrent()
        }
    }
}
