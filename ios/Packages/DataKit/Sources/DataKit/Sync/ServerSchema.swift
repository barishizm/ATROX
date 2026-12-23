/// Columns the app can already fill but a project only has once its migration ran. A flag stays off until then: the app
/// keeps the value on the device, sends nothing about it and never lets a server row without the column empty it.
public enum ServerSchema {
    /// `profiles.focus_muscles` and `profiles.training_days` (schema_39, docs/BLOCKED.md X16).
    public static let hasTrainingPlanColumns = false
}
