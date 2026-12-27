/// Columns that came to the server after the app could fill them. Production has both since 2026-12-27; a project without
/// them (staging, until its migrations ran) refuses the rows, which then wait on the device.
public enum ServerSchema {
    /// `profiles.focus_muscles` and `profiles.training_days` (schema_39).
    public static let hasTrainingPlanColumns = true
    /// `sets.duration_seconds` (schema_41).
    public static let hasSetDuration = true
}
