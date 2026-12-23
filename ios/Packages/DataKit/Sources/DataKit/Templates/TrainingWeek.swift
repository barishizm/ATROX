import Foundation

/// The weekdays someone trains on, in `Calendar` numbers (1 = Sunday … 7 = Saturday). Asked once, in the first setup;
/// the program, the reminders and the weekly goal all read the same answer.
public enum TrainingWeek {
    /// Monday first, as the app shows a week.
    public static let order = [2, 3, 4, 5, 6, 7, 1]

    /// Valid weekdays, each once, Monday first.
    public static func sorted(_ days: some Collection<Int>) -> [Int] { order.filter(days.contains) }

    /// A week with that many training days and rest between them where it fits.
    public static func suggested(_ count: Int) -> [Int] {
        switch count {
        case ...1: [2]
        case 2: [2, 5]
        case 3: [2, 4, 6]
        case 4: [2, 3, 5, 6]
        case 5: [2, 3, 4, 5, 6]
        case 6: [2, 3, 4, 5, 6, 7]
        default: order
        }
    }

    /// The same week with more or fewer days: the known ones stay as far as they fit. Someone who was never asked for the
    /// days (none) stays that way.
    public static func resized(_ days: [Int], to count: Int) -> [Int] {
        let known = sorted(days)
        guard !known.isEmpty, count > 0, known.count != count else { return known }
        guard known.count < count else { return Self.days(for: count, chosen: known) }
        let more = (suggested(count) + order).filter { !known.contains($0) }
        var result = known
        for day in more where result.count < count && !result.contains(day) { result.append(day) }
        return sorted(result)
    }

    /// The days of a program laid on the week: the chosen weekdays when the count fits, a spread of them when the
    /// program has fewer days, and all of them (the rest of the program stays without a weekday) when it has more.
    public static func days(for count: Int, chosen: [Int]) -> [Int] {
        let chosen = sorted(chosen)
        guard count > 0 else { return [] }
        guard !chosen.isEmpty else { return suggested(count) }
        guard chosen.count > count else { return chosen }
        return (0..<count).map { chosen[$0 * chosen.count / count] }
    }
}
