/// Columns the app can already fill but a project only has once its migration ran. A flag stays off until then: the app
/// keeps the value on the device, sends nothing about it and never lets a server row without the column empty it.
public enum ServerSchema {
    /// `profiles.focus_muscles` and `profiles.training_days` (schema_39, docs/BLOCKED.md X16).
    public static let hasTrainingPlanColumns = false
    /// `sets.duration_seconds` (schema_41, docs/BLOCKED.md X6). Until then no set is measured in seconds at all: one that
    /// came back from the server would have lost its time.
    public static let hasSetDuration = false
}
