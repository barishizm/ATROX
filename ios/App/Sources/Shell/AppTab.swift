import SwiftUI

enum AppTab: String, CaseIterable, Hashable, Sendable {
    case nutrition, workout, analysis, coach, profile

    /// Where the app opens, every time: the diary. UI tests ask for another tab with `-shell.tab workout`; only the launch argument
    /// counts, not what an earlier version stored under that name.
    static func start(arguments: [String: Any] = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)) -> AppTab {
        (arguments["shell.tab"] as? String).flatMap(AppTab.init) ?? .nutrition
    }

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
