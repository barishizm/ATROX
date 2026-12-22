import DataKit
import Foundation
import UIKit

/// The buttons of the workout Live Activity: they run in the app's process, which the system starts for them if needed.
extension AppContainer {
    func installWorkoutIntentHandler() {
        WorkoutCommandCenter.shared.handler = { [weak self] command in
            guard let self else { return }
            switch command {
            case .completeSet(let id): await completeSetFromLockScreen(id)
            case .skip: await restTimer.skip()
            case .adjust(let seconds): await restTimer.adjust(by: TimeInterval(seconds))
            }
        }
    }

    /// Without a screen (the app was killed during the workout) the stored workout is picked up first.
    private func completeSetFromLockScreen(_ setId: UUID) async {
        if liveWorkout == nil { await makeActiveWorkoutModel()?.load() }
        // An app started only for this button has never been told that it is not on screen.
        await restTimer.scenePhaseChanged(active: UIApplication.shared.applicationState == .active)
        await liveWorkout?.completeFromLockScreen(setId)
        await liveActivity?.requestSync()
    }
}
