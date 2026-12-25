import DataKit
import Foundation
import Observation

/// Owns the active-workout screen's model and whether its full-screen cover is open. The cover can be minimized
/// (closed) while the workout keeps running; the mini bar above the tab bar reopens it.
@MainActor
@Observable
final class ActiveWorkoutPresenter {
    private(set) var model: ActiveWorkoutModel?
    var isPresented = false
    /// A restored workout that nobody touched for hours: the shell asks whether to finish or discard it.
    var asksAboutStaleWorkout = false
    private var askedAt: Date?
    @ObservationIgnored private var preparing: Task<Void, Never>?
    @ObservationIgnored private var isRepeating = false
    /// The program day a link or shortcut pointed to no longer exists.
    var routineUnavailable = false
    /// The workout could not be started for another reason (the store refused it).
    var startFailed = false
    /// The summary of the workout that was just finished; shown in place of the workout screen.
    private(set) var summary: WorkoutSummaryModel?
    private var finishedWorkouts: Int?

    var hasActiveWorkout: Bool { model?.isActive == true }

    /// Loads the shared session (restoring a workout that survived an app kill). Safe to call repeatedly.
    func prepare(container: AppContainer) async {
        // The launch and a link can both ask: the second waits for the same model instead of making another one.
        if let preparing { return await preparing.value }
        guard model == nil else { return }
        let task = Task {
            model = await container.makeActiveWorkoutModel()
            await model?.load()
            checkStale()
        }
        preparing = task
        await task.value
        preparing = nil
    }

    /// At launch and whenever the app comes back: a workout left open overnight is finished at its last set, not at the
    /// moment somebody notices it. "Keep" is an answer for the next hours too.
    func checkStale(now: Date = Date()) {
        guard let session = model?.session, session.isStale else { return }
        if let askedAt, now.timeIntervalSince(askedAt) < WorkoutSession.staleAfter { return }
        askedAt = now
        asksAboutStaleWorkout = true
    }

    /// "Finish" for a forgotten workout: ends it at its last set.
    func finishStale(container: AppContainer) async {
        guard let model else { return }
        await model.dismissKeypad()
        model.undo = nil
        guard let result = try? await model.session.finishAtLastActivity() else { return }
        await finished(result, model: model, container: container)
    }

    /// "Discard" for a forgotten workout.
    func discardStale() async {
        await model?.cancel()
        ended()
    }

    /// The unit or the language was changed: the workout in progress shows it too, like every other screen.
    func displayChanged(container: AppContainer) async {
        guard let model else { return }
        await container.applyDisplay(to: model)
    }

    func resume() { if hasActiveWorkout { isPresented = true } }

    func startEmpty(container: AppContainer) async {
        await prepare(container: container)
        guard let model else { return }
        if !model.isActive { try? await model.session.startEmpty() }
        isPresented = model.isActive
    }

    /// "Repeat" from the history: starts a copy of a finished workout. False when a workout is already running or the
    /// copy could not be started.
    func startRepeating(_ workout: WorkoutSnapshot, container: AppContainer) async -> Bool {
        // A second touch while the first is being answered.
        guard !isRepeating, !isPresented else { return true }
        isRepeating = true
        defer { isRepeating = false }
        await prepare(container: container)
        guard let model, !model.isActive else { return false }
        do { try await model.session.startRepeating(workout) } catch { return false }
        isPresented = true
        return true
    }

    func start(routineId: UUID, dayId: UUID, container: AppContainer) async {
        await prepare(container: container)
        guard let model else { return }
        if !model.isActive {
            do { try await model.session.start(routineId: routineId, dayId: dayId) } catch WorkoutSessionError.unknownRoutineDay {
                routineUnavailable = true
                await container.refreshWidgets()
            } catch {
                // A workout that was still in the store is picked up instead: that one opens, nothing failed.
                startFailed = !model.isActive
            }
        }
        isPresented = model.isActive
    }

    /// The workout ended (finished, discarded or cancelled): close the screen.
    func ended() { isPresented = false }

    /// A finish went through: a kept workout is written to Apple Health and shown on the summary screen; a
    /// discarded one just closes the screen.
    func finished(_ result: WorkoutSession.FinishResult, model: ActiveWorkoutModel, container: AppContainer) async {
        guard case .finished(let workout) = result else { return ended() }
        // Read first: the scores are worked out again soon after the last save.
        let before = container.scoreCenterState?.center.overview
        AppAnalytics.shared.send(.firstWorkoutFinished)
        let records = await model.summaryRecords(for: workout)
        let names = model.exerciseNames(of: workout)
        model.confirmedSets = [:]
        if let recorder = container.workoutHealthRecorder() { Task { await recorder.record(workoutId: workout.id) } }
        // A forgotten workout finished from the alert has no open screen to show a summary on: its moments play straight
        // away, and no summary is left behind for the next workout's screen.
        guard isPresented else { return await container.rewards.didLog() }
        // The summary shows the XP itself; the streak and rank moments wait until it closes.
        container.rewards.hold()
        await container.rewards.didLog()
        let made = await container.makeSummaryModel(
            workout: workout, records: records, names: names, unit: model.unit, decimalSeparator: model.decimalSeparator
        )
        finishedWorkouts = await container.finishedWorkoutCount()
        // Complete before it is shown, so nothing slides in and pushes the rest of the page down.
        made?.reward = container.rewards.lastChange
        made?.rank = container.rewards.snapshot.rank
        made?.after = await container.afterWorkout(workout)
        await container.loadCardio()
        if let day = workout.routineDayId { made?.dayArt = await container.dayPictures(items: container.exerciseItems())[day] }
        if let made { followScore(of: made, workout: workout, names: names, before: before, container: container) }
        // Closed or left through a link meanwhile: the summary must not wait for the next workout's screen.
        guard let made, isPresented else {
            container.rewards.release(droppingXP: false)
            return ended()
        }
        summary = made
    }

    /// The score is worked out while the page opens; the summary shows how far this workout moved it.
    private func followScore(
        of summary: WorkoutSummaryModel, workout: WorkoutSnapshot, names: [ExerciseRef: String], before: ScoreOverview?, container: AppContainer
    ) {
        let goals = container.goalStore(for: workout.userId)
        let open = goals.open
        Task {
            await container.refreshScores()
            guard let after = container.scoreCenterState?.center.overview else { return }
            summary.scoreChange = ScoreChange(before: before, after: after, workout: workout, names: names)
            // As the goals count: without the body's own weight.
            let shares = await container.scoreService?.bodyweightShares(userId: workout.userId) ?? [:]
            let estimates = Dictionary(uniqueKeysWithValues: after.exercises.compactMap { id, value in
                value.strength.e1rmKg.map { (id, $0 - (shares[id] ?? 0)) }
            })
            goals.settle(estimates: estimates)
            // Asked of the goals as they stood, since the Today page may have settled them a moment earlier.
            let reached = open.filter { goal in estimates[goal.exerciseId].map { $0 >= goal.targetKg } ?? false }
            if !reached.isEmpty {
                let all = await container.makeHistoryContext()?.loadNames() ?? [:]
                summary.reachedGoals = reached.map { .init(id: $0.id, name: all[$0.exerciseId] ?? "—", targetKg: $0.targetKg) }
            }
        }
    }

    /// Set when the workout just closed was one to ask for a rating after; the shell asks once the screen is gone.
    var asksForReview = false

    /// The summary was saved: close the screen.
    func summaryDone() {
        if let summary, let workouts = finishedWorkouts {
            asksForReview = ReviewPrompt().shouldAsk(
                finishedWorkouts: workouts, brokeRecord: !summary.recordRows.isEmpty, rating: summary.rating
            )
        }
        summary = nil
        isPresented = false
    }
}
