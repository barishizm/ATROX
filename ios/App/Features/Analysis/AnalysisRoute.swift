import Foundation

enum AnalysisRoute: Hashable, Sendable {
    case exerciseDetail(catalogId: String)
    /// Muscle detail page; the value is the catalog muscle name (`"lower_back"`).
    case muscle(String)
    case exerciseScore(catalogId: String)
    /// Weigh-ins and body measurements (the Profile tab's screen, reached from the body block).
    case measurements
    /// The Add Measurements form (weight, progress photos, tape).
    case addMeasurement
    /// The best of every exercise.
    case records
}
