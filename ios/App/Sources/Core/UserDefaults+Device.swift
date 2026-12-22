import Foundation

extension UserDefaults {
    /// Where the app keeps small on-device state. UI tests run a made-up account inside the installed app, so they get
    /// a place of their own and cannot change what the real account sees.
    static var device: UserDefaults {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uitest-fake-auth"), let suite = UserDefaults(suiteName: "uitest") { return suite }
        #endif
        return .standard
    }
}
