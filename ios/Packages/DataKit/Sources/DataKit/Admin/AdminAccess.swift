import Foundation

/// Whether the signed-in account may see the admin tools, and which account that answer belongs to.
/// Only convenience for the UI: the server checks `is_admin()` again on every write.
public struct AdminAccess: Sendable, Equatable {
    public let isAdmin: Bool
    public let userId: UUID?

    public static let none = AdminAccess(isAdmin: false, userId: nil)

    public init(isAdmin: Bool, userId: UUID?) {
        self.isAdmin = isAdmin
        self.userId = userId
    }

    /// The answer as it may stand for `user` before the server is asked: another account, or none, never inherits it.
    public func keeping(user: UUID?) -> AdminAccess {
        guard let user, user == userId else { return .none }
        return self
    }

    /// The state after the server answered for `user` (`nil` when the check failed): a failure keeps an earlier answer
    /// for the same account only, and an answer that arrives after the session changed to `currentUser` is dropped.
    public func answered(_ answer: Bool?, for user: UUID?, currentUser: UUID?) -> AdminAccess {
        guard let user, currentUser == user else { return .none }
        guard let answer else { return keeping(user: user) }
        return AdminAccess(isAdmin: answer, userId: user)
    }
}
