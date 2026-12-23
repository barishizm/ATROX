import Foundation

/// The training log as a spreadsheet, one row per completed set, in the column layout of Strong's export: the one other
/// loggers read, and one this app reads back. Weights are kilograms.
public enum WorkoutCSV {
    static let header = "Date,Workout Name,Duration,Exercise Name,Set Order,Weight (kg),Reps,Distance,Seconds,Notes,Workout Notes,RPE,App"

    /// Says in every row whose file it is, so reading it back never asks what the weights mean.
    static let app = "ATROX"

    /// - Parameter names: display name of every exercise in the workouts.
    public static func text(_ workouts: [WorkoutSnapshot], names: [ExerciseRef: String], timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        var lines = [header]
        for workout in workouts.sorted(by: { $0.startedAt < $1.startedAt }) {
            let minutes = Int(((workout.endedAt ?? workout.startedAt).timeIntervalSince(workout.startedAt) / 60).rounded())
            let duration = minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
            for exercise in workout.exercises {
                var number = 0
                for set in exercise.sets.map(\.input) where set.isCompleted {
                    let order: String
                    switch set.setType {
                    case .warmup: order = "W"
                    case .drop: order = "D"
                    case .failure: order = "F"
                    case .working: number += 1; order = String(number)
                    }
                    let effort = set.rpe ?? set.rir.map { Double(10 - $0) }
                    lines.append([
                        formatter.string(from: workout.startedAt), workout.name ?? "", duration, names[exercise.ref] ?? "", order,
                        plain(set.weightKg), String(set.reps), "0", String(set.durationSeconds ?? 0),
                        exercise.notes ?? "", workout.notes ?? "", effort.map(plain) ?? "", app,
                    ].map(field).joined(separator: ","))
                }
            }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private static func plain(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String((value * 1000).rounded() / 1000)
    }

    /// Quoted when needed. A leading =, +, - or @ would run as a formula in a spreadsheet, so such text gets a quote mark.
    private static func field(_ text: String) -> String {
        var text = text
        if let first = text.first, "=+-@".contains(first), Double(text) == nil { text = "'" + text }
        guard text.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
