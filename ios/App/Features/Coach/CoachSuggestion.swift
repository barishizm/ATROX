import SwiftUI

/// Starter prompts for an empty coach conversation: a pool of 25, of which `randomThree()` picks three to show. A tap
/// sends `promptKey`'s full text as the user's message, so each prompt is written to make the coach read the user's own
/// data (workouts, scores, profile) and answer with concrete numbers. Texts live in the String Catalog (English source,
/// Turkish translation); subtitles are kept short enough for one line.
enum CoachSuggestion: String, CaseIterable, Identifiable {
    case review
    case program
    case weakest
    case plateau
    case deload
    case balance
    case volume
    case today
    case warmup
    case short
    case home
    case squat
    case bench
    case deadlift
    case pullup
    case protein
    case cut
    case bulk
    case recovery
    case cardio
    case compare
    case goal
    case mobility
    case split
    case injury

    var id: String { rawValue }

    /// Three different starters, in random order.
    static func randomThree() -> [CoachSuggestion] { Array(allCases.shuffled().prefix(3)) }

    var systemImage: String {
        switch self {
        case .review: "chart.line.uptrend.xyaxis"
        case .program: "calendar.badge.plus"
        case .weakest: "target"
        case .plateau: "arrow.up.forward"
        case .deload: "battery.50percent"
        case .balance: "scalemass"
        case .volume: "chart.bar.fill"
        case .today: "sun.max"
        case .warmup: "flame"
        case .short: "timer"
        case .home: "house"
        case .squat: "figure.cross.training"
        case .bench: "figure.strengthtraining.functional"
        case .deadlift: "figure.strengthtraining.traditional"
        case .pullup: "figure.climbing"
        case .protein: "fork.knife"
        case .cut: "arrow.down.circle"
        case .bulk: "arrow.up.circle"
        case .recovery: "bed.double"
        case .cardio: "heart"
        case .compare: "person.3"
        case .goal: "flag.checkered"
        case .mobility: "figure.flexibility"
        case .split: "square.grid.2x2"
        case .injury: "bandage"
        }
    }

    // Built as a `String` first: an interpolated literal handed straight to `LocalizedStringKey` would become the
    // format key "coach.suggestion.%@.title" and never match the catalog.
    var titleKey: LocalizedStringKey { LocalizedStringKey(key("title")) }
    var subtitleKey: LocalizedStringKey { LocalizedStringKey(key("subtitle")) }
    var promptKey: String { key("prompt") }

    private func key(_ part: String) -> String { "coach.suggestion." + rawValue + "." + part }
}
