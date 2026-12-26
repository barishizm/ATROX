import Foundation

/// Which meal a food belongs to when nobody said so. Works on the phone, from four things: the clock, when this person
/// usually eats what, what the day already has, and how much food it is. A meal named in the description wins over all.
///
/// Fixed hours alone are wrong for everyone who eats late, works nights or fasts, so the hours are only a starting point
/// that a few days of the person's own logs outweigh. Reasons and sources: docs/DECISIONS.md D61.
public struct MealGuesser: Sendable {
    public struct Eaten: Sendable, Equatable {
        public let at: Date
        public let meal: MealType

        public init(at: Date, meal: MealType) {
            self.at = at
            self.meal = meal
        }
    }

    /// How far back logs say something about today's habits.
    public static let window: TimeInterval = 28 * 86_400

    private let eaten: [Eaten]
    private let calendar: Calendar

    /// `eaten`: what was logged in the last weeks, the day in question included.
    public init(eaten: [Eaten], calendar: Calendar = .current) {
        self.eaten = eaten
        self.calendar = calendar
    }

    /// - Parameter knowsTime: false when `date` only says the day (food added to a past day): then the clock and the habits
    ///   say nothing, and the first main meal the day does not have yet is the best guess.
    public func meal(at date: Date, calories: Double? = nil, words: String? = nil, knowsTime: Bool = true) -> MealType {
        if let named = words.flatMap(Self.named) { return named }
        let sameDay = eaten.filter { calendar.isDate($0.at, inSameDayAs: date) }
        guard knowsTime else {
            let had = Set(sameDay.map(\.meal))
            return [.breakfast, .lunch, .dinner].first { !had.contains($0) } ?? .snack
        }
        let habits = habits(at: date)
        var best = (meal: MealType.snack, score: 0.0)
        for meal in MealType.allCases {
            var score = Self.usual(meal, minute: minute(of: date)) * Self.startingWeight + (habits[meal] ?? 0)
            let gaps = sameDay.filter { $0.meal == meal }.map { abs($0.at.timeIntervalSince(date)) }
            if let gap = gaps.min() {
                if gap <= Self.sitting {
                    // A drink or a second plate goes with what is on the table.
                    score *= 6
                } else if meal != .snack {
                    // Had already: another one is more likely something in between.
                    score *= 0.25
                }
            }
            if let calories {
                if meal != .snack, calories < 150 { score *= 0.35 }
                if meal == .snack, calories >= 450 { score *= 0.35 }
            }
            if score > best.score { best = (meal, score) }
        }
        return best.meal
    }

    // MARK: Clock and habits

    /// Foods logged this close together were eaten together.
    private static let sitting: TimeInterval = 45 * 60
    /// The usual hours count as much as this many days of the person's own.
    private static let startingWeight = 3.0

    private static func usual(_ meal: MealType, minute: Double) -> Double {
        switch meal {
        case .breakfast: bell(distance(minute, 8.5 * 60), width: 105)
        case .lunch: bell(distance(minute, 13 * 60), width: 90)
        case .dinner: bell(distance(minute, 19.25 * 60), width: 105)
        // Any time; it wins where no main meal is near.
        case .snack: 0.2
        }
    }

    /// One vote per meal and day near this time of day, last week's worth more than last month's.
    private func habits(at date: Date) -> [MealType: Double] {
        struct Key: Hashable { let day: Date; let meal: MealType }
        let now = minute(of: date)
        var votes: [Key: Double] = [:]
        for entry in eaten where entry.at < date && !calendar.isDate(entry.at, inSameDayAs: date) && !isOnlyADay(entry.at) {
            let age = date.timeIntervalSince(entry.at)
            guard age <= Self.window else { continue }
            let vote = Self.bell(Self.distance(minute(of: entry.at), now), width: 45) * pow(0.5, age / (14 * 86_400))
            let key = Key(day: calendar.startOfDay(for: entry.at), meal: entry.meal)
            votes[key] = max(votes[key] ?? 0, vote)
        }
        return votes.reduce(into: [:]) { $0[$1.key.meal, default: 0] += $1.value }
    }

    /// Food added to a past day is written down for noon sharp, whatever it was.
    private func isOnlyADay(_ date: Date) -> Bool {
        let parts = calendar.dateComponents([.hour, .minute, .second, .nanosecond], from: date)
        return parts.hour == 12 && parts.minute == 0 && parts.second == 0 && parts.nanosecond == 0
    }

    private func minute(of date: Date) -> Double {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return Double((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    }

    /// Round the clock: 23:30 and 00:30 are an hour apart.
    private static func distance(_ first: Double, _ second: Double) -> Double {
        let gap = abs(first - second)
        return min(gap, 1440 - gap)
    }

    private static func bell(_ distance: Double, width: Double) -> Double { exp(-(distance * distance) / (2 * width * width)) }

    // MARK: Words

    private static let turkish: [String: MealType] = [
        "sabah": .breakfast, "sabahleyin": .breakfast, "kahvalti": .breakfast, "kahvaltida": .breakfast, "kahvaltiya": .breakfast,
        "kahvaltim": .breakfast, "kahvaltimda": .breakfast, "sahur": .breakfast, "sahurda": .breakfast,
        "ogle": .lunch, "oglen": .lunch, "ogleyin": .lunch, "oglenleyin": .lunch,
        "aksam": .dinner, "aksamleyin": .dinner, "iftar": .dinner, "iftarda": .dinner,
        "atistirmalik": .snack, "atistirdim": .snack
    ]
    private static let english: [String: MealType] = [
        "breakfast": .breakfast, "lunch": .lunch, "dinner": .dinner, "supper": .dinner, "snack": .snack
    ]
    /// "Breakfast tea" and "a lunch box" name no meal; "for breakfast" does.
    private static let before: Set<String> = ["for", "at", "my", "as"]
    /// "Yesterday's dinner, warmed up" says when it was cooked, not when it is eaten.
    private static let leftovers: Set<String> = ["kalan", "kalanlar", "artan", "dunku", "dunden", "leftover", "leftovers", "yesterday", "yesterdays"]

    /// The one meal the words name, if they name exactly one.
    static func named(_ text: String) -> MealType? {
        let words = SearchFolding.fold(text).lowercased().replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "")
            .split { !$0.isLetter }.map(String.init).filter { !["a", "an", "the"].contains($0) }
        guard leftovers.isDisjoint(with: words) else { return nil }
        var found: Set<MealType> = []
        for (index, word) in words.enumerated() {
            if let meal = turkish[word] { found.insert(meal) }
            if let meal = english[word], index > 0, before.contains(words[index - 1]) { found.insert(meal) }
            if word == "ara", index + 1 < words.count, words[index + 1].hasPrefix("ogun") { found.insert(.snack) }
        }
        return found.count == 1 ? found.first : nil
    }
}
