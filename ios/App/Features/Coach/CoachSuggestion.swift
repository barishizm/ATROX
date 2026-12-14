import SwiftUI

/// The three starter prompts on an empty coach conversation. A tap sends `promptKey`'s full text as the user's
/// message, so each prompt is written to make the coach read the user's own data (workouts, scores, profile) and
/// answer with concrete numbers. Texts live in the String Catalog (English source, Turkish translation).
enum CoachSuggestion: String, CaseIterable, Identifiable {
    case review
    case program
    case weakest

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .review: "chart.line.uptrend.xyaxis"
        case .program: "calendar.badge.plus"
        case .weakest: "target"
        }
    }

    // Built as a `String` first: an interpolated literal handed straight to `LocalizedStringKey` would become the
    // format key "coach.suggestion.%@.title" and never match the catalog.
    var titleKey: LocalizedStringKey { LocalizedStringKey(key("title")) }
    var subtitleKey: LocalizedStringKey { LocalizedStringKey(key("subtitle")) }
    var promptKey: String { key("prompt") }

    private func key(_ part: String) -> String { "coach.suggestion." + rawValue + "." + part }
}
