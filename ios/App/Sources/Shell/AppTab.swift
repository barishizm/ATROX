import SwiftUI

enum AppTab: String, CaseIterable, Hashable, Sendable {
    case nutrition, workout, analysis, coach, profile

    private static let startKey = "shell.tab"

    /// Where the app opens: the workout, or the diary for who left the app there. The other tabs are visits.
    static func start(_ defaults: UserDefaults = .device) -> AppTab {
        defaults.string(forKey: startKey) == AppTab.nutrition.rawValue ? .nutrition : .workout
    }

    func rememberAsStart(_ defaults: UserDefaults = .device) {
        if self == .workout || self == .nutrition { defaults.set(rawValue, forKey: Self.startKey) }
    }

    /// A new account starts at the workout, whoever used this phone before.
    static func forgetStart(_ defaults: UserDefaults = .device) { defaults.removeObject(forKey: startKey) }

    var title: LocalizedStringKey {
        switch self {
        case .nutrition: "shell.tabbar.nutrition"
        case .workout: "shell.tabbar.workout"
        case .analysis: "shell.tabbar.analysis"
        case .coach: "shell.tabbar.coach"
        case .profile: "shell.tabbar.profile"
        }
    }

    var systemImage: String {
        switch self {
        case .nutrition: "fork.knife"
        case .workout: "dumbbell"
        case .analysis: "chart.line.uptrend.xyaxis"
        case .coach: "bubble.left.and.text.bubble.right"
        case .profile: "person"
        }
    }
}
