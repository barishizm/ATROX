import Foundation

/// The empty conversation's greeting, by the time of day on the device.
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

    /// "İyi akşamlar, Barış" when the profile has a first name, otherwise just the greeting.
    static func text(for date: Date, firstName: String?, locale: Locale, calendar: Calendar = .current) -> String {
        let base = key(for: date, calendar: calendar)
        guard let firstName, !firstName.isEmpty else { return LocalizedText.string(base, locale: locale, arguments: []) }
        return LocalizedText.string("\(base).named %@", locale: locale, arguments: [firstName])
    }
}
