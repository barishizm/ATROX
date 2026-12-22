import DataKit
import Foundation
import UIKit

/// The buttons of the workout Live Activity: they run in the app's process, which the system starts for them if needed.
extension AppContainer {
    func installWorkoutIntentHandler() {
        restTimer.restore()
        WorkoutCommandCenter.shared.handler = { [weak self] command in
            guard let self else { return }
            // After a kill there is no activity to update until the workout is picked up again.
            if liveWorkout == nil { await makeActiveWorkoutModel()?.load() }
            // An app started only for this button has never been told that it is not on screen.
            await restTimer.scenePhaseChanged(active: UIApplication.shared.applicationState == .active)
            switch command {
            case .completeSet(let id): await liveWorkout?.completeFromLockScreen(id)
            case .skip: await restTimer.skip()
            case .adjust(let seconds): await restTimer.adjust(by: TimeInterval(seconds))
            }
            await liveActivity?.requestSync()
        }
    }
}
