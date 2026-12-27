import Foundation

/// Whether the last e-mail link this device asked for resets a password. Kept on disk next to the SDK's PKCE verifier
/// (which also belongs to the last request only), because the app may be closed before the link is opened.
public struct PendingAuthLink: @unchecked Sendable {  // UserDefaults is thread-safe.
    private static let key = "auth.pendingLink.isPasswordReset"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var isPasswordReset: Bool {
        get { defaults.bool(forKey: Self.key) }
        nonmutating set { defaults.set(newValue, forKey: Self.key) }
    }
}
