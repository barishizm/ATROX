@testable import DataKit
import Foundation
import Supabase
import Testing

/// Opening the app must not depend on the network: it opens on the stored session and the token is refreshed behind it.
@Suite("Session restore")
struct SessionRestoreTests {
    /// The auth server: silent until it is told what to answer, like a phone with one bar of signal. Each test talks to
    /// a host of its own, so a refresh still running behind an earlier test is not counted here.
    final class SilentServer: URLProtocol, @unchecked Sendable {
        nonisolated(unsafe) private static var answers: [String: (status: Int, body: String)] = [:]
        nonisolated(unsafe) private static var requests: [String: Int] = [:]
        private static let lock = NSLock()

        static func respond(_ host: String, _ status: Int, _ body: String) { lock.withLock { answers[host] = (status, body) } }
        static func requestCount(_ host: String) -> Int { lock.withLock { requests[host] ?? 0 } }

        private var timer: Task<Void, Never>?

        override static func canInit(with request: URLRequest) -> Bool { true }
        override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {
            let host = request.url?.host ?? ""
            Self.lock.withLock { Self.requests[host, default: 0] += 1 }
            timer = Task {
                while !Task.isCancelled {
                    if let answer = Self.lock.withLock({ Self.answers[host] }), let url = request.url,
                       let response = HTTPURLResponse(
                           url: url, statusCode: answer.status, httpVersion: nil,
                           headerFields: ["Content-Type": "application/json", "x-supabase-api-version": "2024-01-01"]
                       ) {
                        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                        client?.urlProtocol(self, didLoad: Data(answer.body.utf8))
                        client?.urlProtocolDidFinishLoading(self)
                        return
                    }
                    try? await Task.sleep(for: .milliseconds(5))
                }
            }
        }
        override func stopLoading() { timer?.cancel() }
    }

    final class MemoryStorage: AuthLocalStorage, @unchecked Sendable {
        private let lock = NSLock()
        private var values: [String: Data] = [:]
        func store(key: String, value: Data) throws { lock.withLock { values[key] = value } }
        func retrieve(key: String) throws -> Data? { lock.withLock { values[key] } }
        func remove(key: String) throws { lock.withLock { values[key] = nil } }
    }

    private static let userId = UUID()
    private let host = "\(UUID().uuidString.lowercased()).test"

    private static func sessionJSON(expiresIn: TimeInterval, access: String) -> String {
        """
        {"access_token":"\(access)","token_type":"bearer","expires_in":3600,
        "expires_at":\(Int(Date().timeIntervalSince1970 + expiresIn)),"refresh_token":"refresh-\(access)",
        "user":{"id":"\(userId.uuidString)","app_metadata":{},"user_metadata":{"onboarding_complete":true},
        "aud":"authenticated","email":"a@b.co","created_at":"2026-01-01T00:00:00Z","updated_at":"2026-01-01T00:00:00Z"}}
        """
    }

    private func makeService(storedSessionExpiresIn seconds: TimeInterval?, storage: MemoryStorage = MemoryStorage()) throws -> SupabaseAuthService {
        if let seconds {
            let json = Data(Self.sessionJSON(expiresIn: seconds, access: "old").utf8)
            let session = try AuthClient.Configuration.jsonDecoder.decode(Session.self, from: json)
            try storage.store(key: "test-session", value: JSONEncoder().encode(session))
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SilentServer.self]
        return SupabaseAuthService(client: SupabaseClient(
            supabaseURL: try #require(URL(string: "https://\(host)")), supabaseKey: "key",
            options: SupabaseClientOptions(
                auth: .init(storage: storage, storageKey: "test-session", autoRefreshToken: false),
                global: .init(session: URLSession(configuration: configuration))
            )
        ))
    }

    private func eventually(_ condition: () async -> Bool) async -> Bool {
        for _ in 0..<600 {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return false
    }

    @Test(.timeLimit(.minutes(1))) func anExpiredSessionOpensTheAppWithoutWaitingForTheServer() async throws {
        let service = try makeService(storedSessionExpiresIn: -600)
        let started = ContinuousClock.now
        let state = await service.restoreSession()
        #expect(ContinuousClock.now - started < .seconds(1))
        guard case .signedIn(let user) = state else { Issue.record("not signed in: \(state)"); return }
        #expect(user.id == Self.userId)
        #expect(user.onboardingComplete)
        #expect(await eventually { SilentServer.requestCount(host) > 0 }, "the token is refreshed behind the screen")
        SilentServer.respond(host, 200, Self.sessionJSON(expiresIn: 3600, access: "new"))
        #expect(await service.accessToken() == "new")
    }

    @Test(.timeLimit(.minutes(1))) func aRevokedSessionSignsOutOnceTheServerSaysSo() async throws {
        let service = try makeService(storedSessionExpiresIn: -600)
        let updates = service.stateUpdates()
        guard case .signedIn = await service.restoreSession() else { Issue.record("not signed in"); return }
        SilentServer.respond(host, 400, #"{"code":"refresh_token_not_found","message":"Invalid Refresh Token"}"#)
        var iterator = updates.makeAsyncIterator()
        #expect(await iterator.next() == .signedOut)
    }

    @Test(.timeLimit(.minutes(1))) func aServerErrorKeepsTheUserIn() async throws {
        let service = try makeService(storedSessionExpiresIn: -600)
        SilentServer.respond(host, 429, #"{"code":"over_request_rate_limit","message":"slow down"}"#)
        _ = await service.restoreSession()
        #expect(await service.accessToken() == nil, "no token yet")
        await #expect(throws: (any Error).self, "the sync learns that it is worth another try") { try await service.sessionToken() }
        guard case .signedIn = await service.restoreSession() else { Issue.record("a rate limit signed the user out"); return }
    }

    /// A's refresh is still out when A signs out and B signs in; its refusal must not end B's session.
    @Test(.timeLimit(.minutes(1))) func aLateRefusalDoesNotEndTheNextSession() async throws {
        let storage = MemoryStorage()
        let service = try makeService(storedSessionExpiresIn: -600, storage: storage)
        _ = await service.restoreSession()
        #expect(await eventually { SilentServer.requestCount(host) > 0 })
        let json = Data(Self.sessionJSON(expiresIn: 3000, access: "second").utf8)
        let second = try AuthClient.Configuration.jsonDecoder.decode(Session.self, from: json)
        try storage.store(key: "test-session", value: JSONEncoder().encode(second))
        SilentServer.respond(host, 400, #"{"code":"refresh_token_not_found","message":"Invalid Refresh Token"}"#)
        try await Task.sleep(for: .milliseconds(200))
        #expect(await service.accessToken() == "second")
    }

    @Test func withoutAStoredSessionTheUserIsSignedOut() async throws {
        #expect(await (try makeService(storedSessionExpiresIn: nil)).restoreSession() == .signedOut)
        #expect(try await (try makeService(storedSessionExpiresIn: nil)).sessionToken() == nil)
        #expect(SilentServer.requestCount(host) == 0)
    }

    @Test func aValidSessionNeedsNoRequest() async throws {
        guard case .signedIn = await (try makeService(storedSessionExpiresIn: 3000)).restoreSession() else {
            Issue.record("not signed in"); return
        }
        #expect(SilentServer.requestCount(host) == 0)
    }
}
