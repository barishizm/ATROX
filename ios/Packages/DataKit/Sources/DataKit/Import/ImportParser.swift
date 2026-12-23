import Foundation

/// Reads the workout exports of Hevy and Strong (docs/RESEARCH.md, "Export formats"). One row is one set in both.
public enum ImportParser {
    public static func parse(_ data: Data, timeZone: TimeZone = .current) throws -> ImportedHistory {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) ?? String(data: data, encoding: .isoLatin1),
              let table = CSVTable(text) else { throw ImportError.unknownFormat }
        let columns = Set(table.columns)
        let history: ImportedHistory
        if columns.isSuperset(of: ["exercise_title", "start_time", "set_type"]) {
            history = hevy(table, timeZone: timeZone)
        } else if columns.isSuperset(of: ["date", "exercise name", "set order"]) {
            history = strong(table, timeZone: timeZone)
        } else {
            throw ImportError.unknownFormat
        }
        guard !history.workouts.isEmpty else { throw ImportError.empty }
        return history
    }

    // MARK: Hevy

    private static func hevy(_ table: CSVTable, timeZone: TimeZone) -> ImportedHistory {
        let unit: ImportedHistory.Unit = table.columns.contains("weight_lbs") ? .pounds : .kilograms
        let weightColumn = unit == .pounds ? "weight_lbs" : "weight_kg"
        var builder = Builder(source: .hevy)
        var dates = DateReader(timeZone: timeZone)
        for row in table.rows {
            guard let start = dates.date(row["start_time"]) else { builder.skippedRows += 1; continue }
            let end = dates.date(row["end_time"]) ?? start
            let type: SetType = switch row["set_type"]?.lowercased() {
            case "warmup": .warmup
            case "dropset": .drop
            case "failure": .failure
            default: .working
            }
            builder.add(
                workout: .init(name: row["title"], start: start, end: end, notes: row["description"]),
                exercise: row["exercise_title"], superset: row["superset_id"].flatMap { $0.isEmpty ? nil : $0 }, notes: row["exercise_notes"],
                set: set(
                    weight: number(row[weightColumn]), unit: unit, reps: number(row["reps"]), seconds: number(row["duration_seconds"]),
                    rpe: number(row["rpe"]), type: type
                )
            )
        }
        return builder.history(needsUnit: false)
    }

    // MARK: Strong

    private static func strong(_ table: CSVTable, timeZone: TimeZone) -> ImportedHistory {
        let weightColumn = table.columns.first { $0.hasPrefix("weight") && !$0.contains("unit") } ?? "weight"
        let headerUnit: ImportedHistory.Unit? = weightColumn.contains("kg") ? .kilograms : weightColumn.contains("lb") ? .pounds : nil
        let hasUnitColumn = table.columns.contains("weight unit")
        let durationColumn = table.columns.first { $0.contains("duration") } ?? "duration"
        var builder = Builder(source: table.rows.first?["app"] == WorkoutCSV.app ? .atrox : .strong)
        var dates = DateReader(timeZone: timeZone)
        for row in table.rows {
            let order = row["set order"]?.lowercased() ?? ""
            // Rest periods and notes have rows of their own.
            if order.contains("rest") || order.contains("note") { continue }
            guard let start = dates.date(row["date"]) else { builder.skippedRows += 1; continue }
            let type: SetType = switch order {
            case "w": .warmup
            case "d": .drop
            case "f": .failure
            default: .working
            }
            let rowUnit: ImportedHistory.Unit? = hasUnitColumn ? (row["weight unit"]?.lowercased().hasPrefix("lb") == true ? .pounds : .kilograms) : headerUnit
            builder.add(
                workout: .init(
                    name: row["workout name"], start: start, end: start.addingTimeInterval(duration(row[durationColumn])), notes: row["workout notes"]
                ),
                exercise: row["exercise name"], superset: nil, notes: row["notes"],
                set: set(
                    weight: number(row[weightColumn]), unit: rowUnit, reps: number(row["reps"]), seconds: number(row["seconds"]),
                    rpe: number(row["rpe"]), type: type
                )
            )
        }
        return builder.history(needsUnit: headerUnit == nil && !hasUnitColumn)
    }

    // MARK: Values

    /// nil for a row with neither repetitions nor a time, and for numbers no set can have.
    static func set(
        weight: Double?, unit: ImportedHistory.Unit?, reps: Double?, seconds: Double?, rpe: Double?, type: SetType,
        takesTimes: Bool = ServerSchema.hasSetDuration
    ) -> SetInput? {
        let reps = reps ?? 0
        let held = takesTimes && reps < 1 ? seconds.map { Int(min(max($0, 0), 1e6).rounded()) } : nil
        guard (1...100).contains(reps) || (held ?? 0) > 0 else { return nil }
        let raw = max(0, weight ?? 0)
        let effort = rpe.flatMap { (1...10).contains($0) ? $0 : nil }
        let input = SetInput(
            weightKg: unit?.kilograms(raw) ?? raw, reps: Int(reps), rpe: effort,
            rir: effort.flatMap { $0 == $0.rounded() ? Int(10 - $0) : nil }, setType: type, isCompleted: true,
            durationSeconds: held
        )
        // Pounds without a label may be up to the same limit in kilograms; checked again when stored.
        return (try? input.validated()) ?? nil
    }

    static func number(_ text: String?) -> Double? {
        guard let text = text?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
        return Double(text) ?? Double(text.replacingOccurrences(of: ",", with: "."))
    }

    /// "1h 5m", "45m", "3600", "58 min".
    static func duration(_ text: String?) -> TimeInterval {
        guard let text = text?.lowercased().trimmingCharacters(in: .whitespaces), !text.isEmpty else { return 0 }
        if let seconds = number(text) { return max(0, seconds) }
        var total = 0.0, digits = ""
        for character in text {
            if character.isNumber || character == "." { digits.append(character); continue }
            guard let value = Double(digits) else { continue }
            switch character {
            case "h": total += value * 3600
            case "m": total += value * 60
            case "s": total += value
            default: continue
            }
            digits = ""
        }
        return total
    }
}

/// Collects rows into workouts and exercises, in file order.
private struct Builder {
    struct Head {
        var name: String?
        var start: Date
        var end: Date
        var notes: String?
    }

    let source: ImportedHistory.Source
    var skippedRows = 0
    private var workouts: [ImportedHistory.Workout] = []
    private var supersets: [String: Int] = [:]
    private var lastSuperset: String?

    init(source: ImportedHistory.Source) { self.source = source }

    mutating func add(workout head: Head, exercise: String?, superset: String?, notes: String?, set: SetInput?) {
        guard let exercise = Self.clean(exercise), let set, head.start <= Date(timeIntervalSinceNow: 86_400) else { skippedRows += 1; return }
        let name = Self.clean(head.name)
        if workouts.last?.start != head.start || workouts.last?.name != name {
            // An end before the start, or one that would make it a day long, is a forgotten timer.
            let length = head.end.timeIntervalSince(head.start)
            workouts.append(.init(
                name: name.map { String($0.prefix(200)) }, start: head.start, end: (0...43_200).contains(length) ? head.end : head.start,
                notes: Self.clean(head.notes).map { String($0.prefix(4000)) }, exercises: []
            ))
            supersets = [:]
            lastSuperset = nil
        }
        var workout = workouts.removeLast()
        if workout.exercises.last?.name != exercise || lastSuperset != superset {
            let group = superset.map { key in
                supersets[key] ?? { let number = supersets.count + 1; supersets[key] = number; return number }()
            }
            workout.exercises.append(.init(name: exercise, supersetGroup: group, notes: Self.clean(notes).map { String($0.prefix(2000)) }, sets: []))
        }
        lastSuperset = superset
        workout.exercises[workout.exercises.count - 1].sets.append(set)
        workouts.append(workout)
    }

    func history(needsUnit: Bool) -> ImportedHistory {
        ImportedHistory(source: source, workouts: workouts.sorted { $0.start < $1.start }, needsUnit: needsUnit, skippedRows: skippedRows)
    }

    private static func clean(_ text: String?) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// Dates as the exports write them. Hevy spells the month in the language of the phone ("22 Dec 2025, 08:00"), so the
/// format that worked for the last row is tried first and the rest only when it fails.
private struct DateReader {
    private var formatters: [DateFormatter]

    init(timeZone: TimeZone) {
        func make(_ format: String, _ locale: String) -> DateFormatter {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: locale)
            formatter.timeZone = timeZone
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.dateFormat = format
            formatter.isLenient = false
            return formatter
        }
        let numeric = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ssXXXXX", "yyyy-MM-dd HH:mm", "yyyy-MM-dd"].map { make($0, "en_US_POSIX") }
        let languages = ["en_US_POSIX", "en_GB", "tr_TR", "de_DE", "es_ES", "fr_FR", "it_IT", "pt_BR", "nl_NL", "pl_PL", "ru_RU", "sv_SE"]
        let spelled = languages.flatMap { language in
            ["d MMM yyyy, HH:mm", "MMM d, yyyy, h:mm a", "d MMM yyyy HH:mm"].map { make($0, language) }
        }
        formatters = numeric + spelled
    }

    mutating func date(_ text: String?) -> Date? {
        guard let text = text?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
        for index in formatters.indices {
            if let date = formatters[index].date(from: text) {
                if index > 0 { formatters.insert(formatters.remove(at: index), at: 0) }
                return date
            }
        }
        return nil
    }
}
