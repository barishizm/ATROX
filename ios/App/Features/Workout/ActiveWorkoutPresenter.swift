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
        guard model == nil else { return }
        model = await container.makeActiveWorkoutModel()
        await model?.load()
        if model?.session.isStale == true { asksAboutStaleWorkout = true }
    }

    /// "Finish" for a forgotten workout: ends it at its last set.
    func finishStale(container: AppContainer) async {
        guard let model, let result = try? await model.session.finishAtLastActivity() else { return }
        await finished(result, model: model, container: container)
    }

    /// "Discard" for a forgotten workout.
    func discardStale() async {
        try? await model?.session.cancel()
        ended()
    }

    /// Rebuilds the screen model so it picks up a changed unit; a workout in progress keeps what it has.
    func rebuild(container: AppContainer) async {
        guard !hasActiveWorkout else { return }
        model = nil
        await prepare(container: container)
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
                startFailed = true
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
        AppAnalytics.shared.send(.firstWorkoutFinished)
        let records = model.summaryRecords(for: workout)
        let names = model.exerciseNames(of: workout)
        model.recordHits = []
        if let recorder = container.workoutHealthRecorder() { Task { await recorder.record(workoutId: workout.id) } }
        // The summary shows the XP itself; the streak and rank moments wait until it closes. A stale workout finished
        // from the launch alert has no open screen to show a summary on, so its moments play straight away.
        let holds = isPresented
        if holds { container.rewards.hold() }
        await container.rewards.didLog()
        let made = await container.makeSummaryModel(
            workout: workout, records: records, names: names, unit: model.unit, decimalSeparator: model.decimalSeparator
        )
        finishedWorkouts = await container.finishedWorkoutCount()
        // Complete before it is shown, so nothing slides in and pushes the rest of the page down.
        made?.reward = container.rewards.lastChange
        made?.rank = container.rewards.snapshot.rank
        summary = made
        if summary == nil {
            container.rewards.release(droppingXP: false)
            ended()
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
