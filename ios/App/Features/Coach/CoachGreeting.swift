import Foundation

/// The empty conversation's greeting, drawn at random each time an empty conversation appears: half the time the plain
/// time-of-day greeting ("İyi akşamlar"), otherwise that time slot's "thoughts" line ("Evening thoughts?") or one of
/// the greetings that fit any hour ("Where should we begin?").
enum CoachGreeting {
    /// How many any-hour greetings the String Catalog holds (`coach.greeting.extra.1` … `.5`), each with a named form.
    static let extraCount = 5

    /// 05–11 morning, 12–16 afternoon, 17–21 evening, otherwise night.
    static func key(for date: Date, calendar: Calendar = .current) -> String {
        switch calendar.component(.hour, from: date) {
        case 5..<12: "coach.greeting.morning"
        case 12..<17: "coach.greeting.afternoon"
        case 17..<22: "coach.greeting.evening"
        default: "coach.greeting.night"
        }
    }

    /// Every key `randomKey(for:)` can return at this hour.
    static func keys(for date: Date, calendar: Calendar = .current) -> [String] {
        let slot = key(for: date, calendar: calendar)
        return [slot, slot + ".thoughts"] + (1...extraCount).map { "coach.greeting.extra.\($0)" }
    }

    /// Half the time the plain time-of-day greeting, otherwise one of the others, each as likely.
    static func randomKey(for date: Date, calendar: Calendar = .current) -> String {
        let all = keys(for: date, calendar: calendar)
        return Bool.random() ? all[0] : all.dropFirst().randomElement() ?? all[0]
    }

    /// The time-of-day greeting: "İyi akşamlar, Barış" when the profile has a first name, otherwise just the greeting.
    static func text(for date: Date, firstName: String?, locale: Locale, calendar: Calendar = .current) -> String {
        text(key: key(for: date, calendar: calendar), firstName: firstName, locale: locale)
    }

    /// The greeting under `key`, with the first name when there is one (each key has a "<key>.named %@" form).
    static func text(key: String, firstName: String?, locale: Locale) -> String {
        guard let firstName, !firstName.isEmpty else { return LocalizedText.string(key, locale: locale, arguments: []) }
        return LocalizedText.string("\(key).named %@", locale: locale, arguments: [firstName])
    }
}
