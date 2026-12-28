import Foundation

enum WorkoutRoute: Hashable, Sendable {
    case exerciseLibrary
    case exerciseDetail(id: String)
    case create
    case templates
    case template(id: String)
    case routine(id: UUID)
    case routineDay(routineId: UUID, dayId: UUID)
    case history
    case cardio
    case records
    case weeklySummary
    case workoutDetail(id: UUID)
    case exerciseHistory(id: String)
}
