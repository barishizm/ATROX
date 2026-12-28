import DataKit
import DesignSystem
import Foundation
import Observation

/// The history list and calendar (P042): finished workouts newest first in pages, plus the month shown in the
/// calendar with its totals. Only a page, the month and nothing else is ever loaded, so 500+ workouts stay smooth.
@MainActor
@Observable
final class HistoryModel {
    static let pageSize = 30

    let context: HistoryContext
    private(set) var workouts: [WorkoutSnapshot] = []
    private(set) var hasMore = true
    private(set) var isLoading = false
    private(set) var didLoad = false
    private(set) var failed = false
    private(set) var names: [String: String] = [:]
    private(set) var month: Date
    private(set) var monthSummary = HistoryMath.MonthSummary(workoutCount: 0, trainedDays: [], totalDuration: 0, totalVolumeKg: 0)
    /// Every day with a workout, for the recaps on offer.
    private(set) var trainedDays: Set<Int> = []
    var calendar: Calendar

    @ObservationIgnored private let events: HistoryEvents

    @ObservationIgnored private let stats: TrainingStats?

    init(context: HistoryContext, events: HistoryEvents, stats: TrainingStats? = nil, calendar: Calendar = .current, now: Date = Date()) {
        self.context = context
        self.events = events
        self.stats = stats
        self.calendar = calendar
        month = now
    }

    // MARK: Loading

    func load() async {
        names = await context.loadNames()
        await reload(count: Self.pageSize)
    }

    /// Reloads the pages already shown (after an edit elsewhere) and the month.
    func refresh() async {
        await reload(count: max(workouts.count, Self.pageSize))
    }

    private func reload(count: Int) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            workouts = try await context.workouts.finishedWorkouts(userId: context.userId, before: nil, limit: count)
            hasMore = workouts.count == count
            try await loadMonth()
            if let stats { trainedDays = Set(await stats.workoutCalendar(userId: context.userId).keys) }
            failed = false
        } catch {
            failed = true
        }
        didLoad = true
    }

    /// The next page; a no-op while loading or when everything is shown.
    func loadMoreIfNeeded(current: WorkoutSnapshot) async {
        guard hasMore, !isLoading, current.id == workouts.last?.id, let cursor = workouts.last?.startedAt else { return }
        isLoading = true
        defer { isLoading = false }
        // Imported workouts can start in the same second, so the next page begins with that second once more; what is
        // already shown of it is asked for on top, or a full page of them would come back again and again.
        let end = cursor.addingTimeInterval(0.001)
        let limit = Self.pageSize + workouts.count { $0.startedAt < end }
        guard let next = try? await context.workouts.finishedWorkouts(userId: context.userId, before: end, limit: limit) else { return }
        let shown = Set(workouts.map(\.id))
        workouts += next.filter { !shown.contains($0.id) }
        hasMore = next.count == limit
    }

    // MARK: Calendar

    func shiftMonth(by delta: Int) async {
        guard let shifted = calendar.date(byAdding: .month, value: delta, to: month) else { return }
        month = shifted
        try? await loadMonth()
    }

    var canShowNextMonth: Bool { HistoryMath.monthRange(containing: month, calendar: calendar).upperBound <= Date() }

    private func loadMonth() async throws {
        let range = HistoryMath.monthRange(containing: month, calendar: calendar)
        let inMonth = try await context.workouts.workouts(userId: context.userId, from: range.lowerBound, to: range.upperBound)
        monthSummary = HistoryMath.monthSummary(of: inMonth.filter { !$0.isTold }, month: month, calendar: calendar)
    }

    // MARK: Delete and undo

    func delete(_ workout: WorkoutSnapshot, title: String) async {
        do {
            try await context.editor.delete(workoutId: workout.id)
            Haptics.play(HapticMoment.removed)
            events.undo = HistoryEvents.PendingUndo(id: workout.id, title: title)
            events.changed()
            await refresh()
        } catch {
            failed = true
        }
    }

    func undoDelete() async {
        guard let pending = events.undo else { return }
        events.undo = nil
        do {
            try await context.editor.undoDelete(workoutId: pending.id)
            Haptics.play(HapticMoment.restored)
            events.changed()
            await refresh()
        } catch {
            failed = true
        }
    }

    // MARK: Display

    /// The first exercise and how many follow it: a list of names never fits the row.
    func exerciseNames(of workout: WorkoutSnapshot) -> String {
        guard let first = workout.exercises.first else { return "—" }
        let name = names[HistoryContext.id(of: first.ref)] ?? "—", others = workout.exercises.count - 1
        return others > 0 ? "\(name) +\(others)" : name
    }

    func volumeText(of workout: WorkoutSnapshot) -> String { context.volumeText(of: workout) }
}
