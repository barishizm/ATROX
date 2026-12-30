import Foundation
import Supabase

/// Supabase-backed `AuthService`. The session lives in the Keychain (SDK default `KeychainLocalStorage`);
/// the SDK refreshes tokens automatically. A failed refresh clears the session and emits `.signedOut`.
public final class SupabaseAuthService: AuthService {
    private let client: SupabaseClient
    private let redirectURL: URL?
    private let apple: (any IDTokenProvider)?
    private let google: (any IDTokenProvider)?
    private let pendingLink: PendingAuthLink

    public init(
        client: SupabaseClient,
        redirectURL: URL? = nil,
        apple: (any IDTokenProvider)? = nil,
        google: (any IDTokenProvider)? = nil,
        pendingLink: PendingAuthLink = PendingAuthLink()
    ) {
        self.client = client
        self.pendingLink = pendingLink
        self.redirectURL = redirectURL
        self.apple = apple
        self.google = google
    }

    public convenience init(
        configuration: SupabaseConfiguration,
        apple: (any IDTokenProvider)? = nil,
        google: (any IDTokenProvider)? = nil
    ) {
        self.init(client: configuration.makeClient(), redirectURL: configuration.redirectURL, apple: apple, google: google)
    }

    // MARK: Session

    /// The stored session, straight away. A token lives for an hour, so at most visits to the gym it has expired;
    /// waiting for the refresh here held the whole app on a spinner for as long as a weak connection took to time out.
    public func restoreSession() async -> AuthState {
        guard let stored = client.auth.currentSession else { return .signedOut }
        if stored.isExpired { refresh(stored) }
        return .signedIn(Self.user(from: stored.user))
    }

    /// Renews an expired token behind the open app. When the server refuses the session itself (revoked, rotated away,
    /// user gone) the stored one is dropped, which reaches the app as `.signedOut` through `stateUpdates()`. Anything
    /// else (offline, a 5xx, a rate limit) says nothing about the session; the next request tries again.
    private func refresh(_ stored: Session) {
        Task { [client] in
            do {
                _ = try await client.auth.session
            } catch {
                // Someone may have signed out and another account in while the answer was on its way.
                guard Self.isDefiniteRejection(error), client.auth.currentSession?.refreshToken == stored.refreshToken else { return }
                try? await client.auth.signOut(scope: .local)
            }
        }
    }

    /// Whether a failed session read means the session is really gone. Everything else (network, 5xx, 429) is transient.
    static func isDefiniteRejection(_ error: any Error) -> Bool {
        if AuthError.map(error) == .sessionExpired { return true }
        if case Supabase.AuthError.api(_, _, _, let response) = error {
            return (400..<500).contains(response.statusCode) && response.statusCode != 429
        }
        return false
    }

    public func stateUpdates() -> AsyncStream<AuthState> {
        let upstream = client.auth.authStateChanges
        return AsyncStream { continuation in
            let task = Task {
                for await (event, session) in upstream {
                    switch event {
                    case .signedOut, .userDeleted:
                        continuation.yield(.signedOut)
                    case .passwordRecovery:
                        if let session { continuation.yield(.passwordRecovery(Self.user(from: session.user))) }
                    case .initialSession, .signedIn, .tokenRefreshed, .userUpdated, .mfaChallengeVerified:
                        if let session, !session.isExpired || event != .initialSession {
                            continuation.yield(.signedIn(Self.user(from: session.user)))
                        } else if event != .initialSession {
                            continuation.yield(.signedOut)
                        }
                        // An expired stored session at launch says nothing yet (offline, the refresh may still
                        // work): `restoreSession` decides, so a late `.initialSession` never signs anyone out.
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: Sign in

    public func signInWithApple() async throws -> AuthUser {
        try await signInWithProvider(.apple, provider: apple)
    }

    public func signInWithGoogle() async throws -> AuthUser {
        try await signInWithProvider(.google, provider: google)
    }

    private func signInWithProvider(_ name: OpenIDConnectCredentials.Provider, provider: (any IDTokenProvider)?) async throws -> AuthUser {
        guard let provider else { throw AuthError.providerUnavailable }
        do {
            let credential = try await provider.credential()
            let session = try await client.auth.signInWithIdToken(
                credentials: .init(
                    provider: name,
                    idToken: credential.idToken,
                    accessToken: credential.accessToken,
                    nonce: credential.nonce
                )
            )
            return Self.user(from: session.user)
        } catch {
            throw AuthError.map(error)
        }
    }

    public func signUp(email: String, password: String, locale: String?) async throws -> SignUpOutcome {
        pendingLink.isPasswordReset = false
        do {
            let data: [String: AnyJSON]? = locale.map { ["locale": .string($0)] }
            let response = try await client.auth.signUp(
                email: email, password: password, data: data, redirectTo: redirectURL
            )
            switch response {
            case .session(let session):
                return .signedIn(Self.user(from: session.user))
            case .user(let user):
                // With confirmation on, GoTrue answers an existing address with a user that has no identities
                // (anti-enumeration). Report it as an already-registered address instead of a phantom pending sign-up.
                if user.identities?.isEmpty == true { throw AuthError.emailAlreadyRegistered }
                return .confirmationRequired(email: email)
            }
        } catch {
            throw AuthError.map(error)
        }
    }

    public func signIn(email: String, password: String) async throws -> AuthUser {
        do {
            let session = try await client.auth.signIn(email: email, password: password)
            return Self.user(from: session.user)
        } catch {
            throw AuthError.map(error)
        }
    }

    public func resendConfirmation(email: String) async throws {
        pendingLink.isPasswordReset = false
        do {
            try await client.auth.resend(email: email, type: .signup, emailRedirectTo: redirectURL)
        } catch {
            throw AuthError.map(error)
        }
    }

    public func sendPasswordReset(email: String) async throws {
        pendingLink.isPasswordReset = true
        do {
            try await client.auth.resetPasswordForEmail(email, redirectTo: redirectURL)
        } catch {
            throw AuthError.map(error)
        }
    }

    public func updatePassword(_ newPassword: String) async throws {
        do {
            try await client.auth.update(user: UserAttributes(password: newPassword))
        } catch {
            throw AuthError.map(error)
        }
    }

    public func markOnboardingComplete() async throws {
        do {
            try await client.auth.update(user: UserAttributes(data: ["onboarding_complete": .bool(true)]))
        } catch {
            throw AuthError.map(error)
        }
    }

    public func signOut() async {
        do {
            try await client.auth.signOut(scope: .local)
        } catch {
            // Offline or already invalid: make sure the local session is gone anyway.
            try? await client.auth.signOut(scope: .local)
        }
    }

    /// The current access token (refreshed first when it expired) for PostgREST and Edge Function calls (P045);
    /// nil when signed out or the refresh failed.
    public func accessToken() async -> String? {
        try? await client.auth.session.accessToken
    }

    /// The access token for the sync, which has to tell two things apart: nil when nobody is signed in or the server ended the
    /// session, an error when the token could not be renewed just now (no connection, a busy server) and may be in a moment.
    public func sessionToken() async throws -> String? {
        do {
            return try await client.auth.session.accessToken
        } catch {
            if client.auth.currentSession == nil || Self.isDefiniteRejection(error) { return nil }
            throw error
        }
    }

    /// Forces a token refresh (the coach stream got a 401 although the cached token looked valid); nil on failure.
    public func refreshedAccessToken() async -> String? {
        try? await client.auth.refreshSession().accessToken
    }

    /// Whether the signed-in account has a Sign in with Apple identity (account deletion must revoke its tokens).
    public func hasAppleIdentity() async -> Bool {
        guard let user = try? await client.auth.session.user else { return false }
        return user.identities?.contains { $0.provider == "apple" } ?? false
    }

    /// With PKCE the SDK never reports `.passwordRecovery` (only the implicit flow does, supabase-swift 2.56), and the
    /// link itself does not say what it is for, so the app remembers what it asked for.
    public func handle(url: URL) async -> AuthLinkResult {
        guard let redirectURL, url.scheme == redirectURL.scheme, url.host() == redirectURL.host() else { return .notHandled }
        do {
            _ = try await client.auth.session(from: url)
            defer { pendingLink.isPasswordReset = false }
            return pendingLink.isPasswordReset ? .passwordRecovery : .signedIn
        } catch {
            return .failed
        }
    }

    // MARK: Mapping

    static func user(from user: User) -> AuthUser {
        let onboarding: Bool
        if case .bool(let done)? = user.userMetadata["onboarding_complete"] { onboarding = done } else { onboarding = false }
        return AuthUser(
            id: user.id,
            email: user.email,
            isEmailConfirmed: user.emailConfirmedAt != nil,
            onboardingComplete: onboarding
        )
    }
}
