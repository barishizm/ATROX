@testable import DataKit
import Foundation
import Supabase
import Testing

/// The SDK signs a reset link in like any other link (PKCE), so the service has to say that a password is still due.
@Suite("Auth links")
struct AuthLinkTests {
    private typealias Server = SessionRestoreTests.SilentServer

    private let host = "\(UUID().uuidString.lowercased()).test"
    private let suite = "auth-link-\(UUID().uuidString)"
    private let storage = SessionRestoreTests.MemoryStorage()

    private static let session = """
        {"access_token":"new","token_type":"bearer","expires_in":3600,
        "expires_at":\(Int(Date().timeIntervalSince1970) + 3600),"refresh_token":"refresh",
        "user":{"id":"\(UUID().uuidString)","app_metadata":{},"user_metadata":{},
        "aud":"authenticated","email":"a@b.co","created_at":"2026-01-01T00:00:00Z","updated_at":"2026-01-01T00:00:00Z"}}
        """

    private func makeService() throws -> SupabaseAuthService {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Server.self]
        let client = SupabaseClient(
            supabaseURL: try #require(URL(string: "https://\(host)")), supabaseKey: "key",
            options: SupabaseClientOptions(
                auth: .init(storage: storage, storageKey: "test-session", flowType: .pkce, autoRefreshToken: false),
                global: .init(session: URLSession(configuration: configuration))
            )
        )
        return SupabaseAuthService(
            client: client, redirectURL: URL(string: "atrox://auth-callback"),
            pendingLink: PendingAuthLink(defaults: try #require(UserDefaults(suiteName: suite)))
        )
    }

    private func open(_ link: String, with service: SupabaseAuthService) async throws -> AuthLinkResult {
        Server.respond(host, 200, Self.session)
        return await service.handle(url: try #require(URL(string: link)))
    }

    @Test(.timeLimit(.minutes(1))) func aResetLinkAsksForTheNewPasswordOnce() async throws {
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let service = try makeService()
        Server.respond(host, 200, "{}")
        try await service.sendPasswordReset(email: "a@b.co")
        // The app may have been closed while the user was in the mail app.
        #expect(try await open("atrox://auth-callback?code=abc", with: makeService()) == .passwordRecovery)

        Server.respond(host, 200, "{}")
        try await service.resendConfirmation(email: "a@b.co")
        #expect(try await open("atrox://auth-callback?code=def", with: service) == .signedIn)
    }

    @Test(.timeLimit(.minutes(1))) func aLaterConfirmationLinkIsNotAReset() async throws {
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let service = try makeService()
        Server.respond(host, 200, "{}")
        try await service.sendPasswordReset(email: "a@b.co")
        try await service.resendConfirmation(email: "a@b.co")
        #expect(try await open("atrox://auth-callback?code=abc", with: service) == .signedIn)
    }

    @Test(.timeLimit(.minutes(1))) func anUnusableLinkKeepsTheResetPending() async throws {
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let service = try makeService()
        Server.respond(host, 200, "{}")
        try await service.sendPasswordReset(email: "a@b.co")
        #expect(try await open("https://example.com?code=abc", with: service) == .notHandled)
        #expect(try await open("atrox://other?code=abc", with: service) == .notHandled)
        #expect(try await open("atrox://auth-callback#access_token=abc&type=recovery", with: service) == .failed)
        #expect(try await open("atrox://auth-callback?error=access_denied&error_code=otp_expired", with: service) == .failed)
        #expect(try await open("atrox://auth-callback?code=abc", with: service) == .passwordRecovery)
    }
}
