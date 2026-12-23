import Foundation

/// The longest texts the server takes (CHECK constraints of the migrations). A row over one of them is refused, and with a
/// workout everything below it, so the rows that are sent keep to them whatever was pasted into a field.
public enum TextLimit {
    /// Programs, days, workouts and own exercises.
    public static let name = 200
    public static let food = 120
    public static let workoutNotes = 4000
    public static let exerciseNotes = 2000
    public static let diaryLabel = 80
    public static let diaryText = 2000
}

extension String {
    /// At most `limit` characters as Postgres counts them (Unicode scalars, not what is seen as one character: a family
    /// emoji is seven), cut between two visible characters. Without U+0000, which Postgres does not store.
    public func clipped(to limit: Int) -> String {
        let clean = unicodeScalars.contains("\0") ? replacingOccurrences(of: "\0", with: "") : self
        guard clean.unicodeScalars.count > limit else { return clean }
        var result = ""
        var count = 0
        for character in clean {
            count += character.unicodeScalars.count
            guard count <= limit else { break }
            result.append(character)
        }
        return result
    }
}
