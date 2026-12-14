import Foundation

/// The empty conversation's greeting: the plain time-of-day line ("Günaydın", "İyi günler", "İyi akşamlar",
/// "İyi geceler"), with the first name when the profile has one.
enum CoachGreeting {
    /// 05–11 morning, 12–16 afternoon, 17–21 evening, otherwise night.
    static func key(for date: Date, calendar: Calendar = .current) -> String {
        switch calendar.component(.hour, from: date) {
        case 5..<12: "coach.greeting.morning"
        case 12..<17: "coach.greeting.afternoon"
        case 17..<22: "coach.greeting.evening"
        default: "coach.greeting.night"
        }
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
