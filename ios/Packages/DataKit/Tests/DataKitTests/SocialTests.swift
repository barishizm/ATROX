import Foundation
import Testing

@testable import DataKit

@Suite struct SocialTextPolicyTests {
    @Test func acceptsPlainUsernames() {
        #expect(SocialTextPolicy.usernameIssue("Iron_Mike") == nil)
        #expect(SocialTextPolicy.canonical("  Iron_Mike ") == "iron_mike")
    }

    @Test func rejectsBadShapes() {
        #expect(SocialTextPolicy.usernameIssue("ab") == .tooShort)
        #expect(SocialTextPolicy.usernameIssue(String(repeating: "a", count: 21)) == .tooLong)
        #expect(SocialTextPolicy.usernameIssue("no spaces") == .invalidCharacters)
        #expect(SocialTextPolicy.usernameIssue("çağrı") == .invalidCharacters)
        #expect(SocialTextPolicy.usernameIssue("Admin") == .reserved)
    }

    @Test func blocklistSeesThroughDisguises() {
        #expect(SocialTextPolicy.usernameIssue("f_u_c_k") == .inappropriate)
        #expect(SocialTextPolicy.usernameIssue("s1kt1r") == .inappropriate)
        #expect(!SocialTextPolicy.isDisplayNameValid("SİKTİR"))
        #expect(!SocialTextPolicy.isDisplayNameValid("AMK"))
        #expect(SocialTextPolicy.isDisplayNameValid("Ayşe Yılmaz"))
        #expect(SocialTextPolicy.isDisplayNameValid("Amanda"))
        #expect(!SocialTextPolicy.isDisplayNameValid("   "))
    }
}

@Suite struct SupabaseSocialServiceTests {
    private func service(status: Int = 200, body: String, record: Recorder = Recorder()) -> SupabaseSocialService {
        SupabaseSocialService(baseURL: URL(string: "https://x.test")!, anonKey: "anon", accessToken: { "tok" }) { request in
            record.requests.withLock { $0.append(request) }
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (Data(body.utf8), response)
        }
    }

    @Test func searchDecodesPeople() async throws {
        let id = UUID()
        let body = """
        [{"user_id":"\(id.uuidString.lowercased())","username":"alice","display_name":"Alice","avatar_mascot":"pink_bunny","avatar_photo":null,\
        "bio":"","is_private":true,"i_follow":"requested","follows_me":true,"is_me":false}]
        """
        let recorder = Recorder()
        let people = try await service(body: body, record: recorder).search(" Ali ")
        #expect(people.map(\.username) == ["alice"])
        #expect(people.first?.avatar == Avatar.mascot("pink_bunny"))
        #expect(people.first?.iFollow == .requested && people.first?.followsMe == true)
        let request = recorder.requests.withLock { $0.first }
        #expect(request?.url?.path == "/rest/v1/rpc/search_people")
        #expect(String(data: request?.httpBody ?? Data(), encoding: .utf8)?.contains("\"ali\"") == true)
    }

    @Test func mapsServerErrors() async {
        let taken = service(status: 400, body: #"{"message":"username_taken","code":"23505"}"#)
        await #expect(throws: SocialError.usernameTaken) {
            _ = try await taken.saveProfile(SocialProfile(username: "alice", displayName: "A"))
        }
        let limited = service(status: 400, body: #"{"message":"rate_limited"}"#)
        await #expect(throws: SocialError.rateLimited) { _ = try await limited.search("ali") }
    }

    @Test func readsUserIDFromJWT() {
        let id = UUID()
        let payload = Data(#"{"sub":"\#(id.uuidString.lowercased())"}"#.utf8).base64EncodedString()
            .replacingOccurrences(of: "=", with: "")
        #expect(SupabaseSocialService.subject(of: "h.\(payload).s") == id)
        #expect(SupabaseSocialService.subject(of: "garbage") == nil)
    }
}

@Suite struct RankingTests {
    private func entry(_ name: String, _ value: Int?) -> RankingEntry {
        RankingEntry(id: UUID(), rank: 0, username: name, displayName: name, value: value)
    }

    @Test func ranksHighestFirstWithSharedRanksOnTies() {
        let ranked = RankingEntry.ranked([entry("c", 50), entry("a", 70), entry("b", 70), entry("d", nil)])
        #expect(ranked.map(\.username) == ["a", "b", "c", "d"])
        #expect(ranked.map(\.rank) == [1, 1, 3, 4])
    }

    @Test func rowsWithoutAValueShareTheLastRank() {
        let ranked = RankingEntry.ranked([entry("a", nil), entry("b", nil), entry("c", 10)])
        #expect(ranked.map(\.rank) == [1, 2, 2])
    }

    @Test func decodesRankingAndPublishResult() async throws {
        let id = UUID()
        let body = """
        [{"rank":1,"user_id":"\(id.uuidString.lowercased())","username":"alice","display_name":"Alice","avatar_emoji":"🔥",\
        "avatar_color":"sky","value":61,"provisional":true,"is_me":true}]
        """
        let recorder = Recorder()
        let rows = try await SupabaseSocialService(baseURL: URL(string: "https://x.test")!, anonKey: "a", accessToken: { "t" }) { request in
            recorder.requests.withLock { $0.append(request) }
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }.ranking(.month)
        #expect(rows.first?.value == 61 && rows.first?.isProvisional == true && rows.first?.isMe == true)
        #expect(recorder.requests.withLock { $0.first?.url?.path } == "/rest/v1/rpc/follow_leaderboard")

        let published = SupabaseSocialService(baseURL: URL(string: "https://x.test")!, anonKey: "a", accessToken: { "t" }) { request in
            #expect(request.url?.path == "/functions/v1/publish-score")
            return (Data(#"{"published":false,"reason":"sharing_off"}"#.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil,
                headerFields: nil)!)
        }
        #expect(try await published.publishScore(ScorePublication(score: 60, isProvisional: false, weeklyWorkouts: 2)) == false)
    }

    @Test func fakePublishesOnlyWhileSharing() async throws {
        let off = FakeSocialService(profile: SocialProfile(username: "me", displayName: "Me"))
        #expect(try await off.publishScore(ScorePublication(score: 60, isProvisional: false, weeklyWorkouts: 2)) == false)
        #expect(try await off.ranking(.score).first?.value == nil)
        let on = FakeSocialService(profile: SocialProfile(username: "me", displayName: "Me", sharesScore: true))
        #expect(try await on.publishScore(ScorePublication(score: 60, isProvisional: false, weeklyWorkouts: 2)) == true)
        #expect(try await on.ranking(.score).first?.value == 60)
    }
}

@Suite struct FollowServiceTests {
    private func service(status: Int = 200, body: String, record: Recorder = Recorder()) -> SupabaseSocialService {
        SupabaseSocialService(baseURL: URL(string: "https://x.test")!, anonKey: "anon", accessToken: { "tok" }) { request in
            record.requests.withLock { $0.append(request) }
            return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    @Test func decodesAProfileViewWithLockedAndVisibleSections() async throws {
        let id = UUID()
        let body = """
        {"user_id":"\(id.uuidString.lowercased())","username":"bob","display_name":"Bob","bio":"lift","avatar_emoji":"💪",
        "avatar_color":"ember","is_private":true,"is_me":false,"i_follow":"following","follows_me":false,
        "followers_count":12,"following_count":3,"pending_count":null,"joined_at":"2026-11-01T10:00:00+00:00",
        "sections":{"activity":"visible","programs":"locked","records":"hidden","body_weight":"hidden"},
        "stats":{"weekly_workouts":3,"workouts_total":40,"score":71,"score_provisional":false},
        "activity":[{"id":"\(UUID().uuidString.lowercased())","name":"Upper","started_at":"2026-11-10T18:00:00+00:00",
        "duration_seconds":3600,"exercise_count":5,"set_count":18,"volume_kg":5400}],
        "programs":null,"records":null,"body_weight":null}
        """
        let view = try #require(try await service(body: body).profileView(of: id, locale: "tr"))
        #expect(view.person.username == "bob" && view.person.iFollow == .following)
        #expect(view.followersCount == 12 && view.stats?.score == 71)
        #expect(view.activityAccess == .visible && view.programsAccess == .locked && view.recordsAccess == .hidden)
        #expect(view.activity.first?.volumeKg == 5400 && view.programs.isEmpty && view.bodyWeight == nil)
    }

    @Test func decodesProgramsRecordsAndBodyWeight() async throws {
        let id = UUID().uuidString.lowercased()
        let body = """
        {"user_id":"\(id)","username":"bob","display_name":"Bob","bio":"","avatar_emoji":"💪","avatar_color":"ember",
        "is_private":false,"is_me":true,"i_follow":"none","follows_me":false,"followers_count":0,"following_count":0,
        "pending_count":2,"joined_at":"2026-11-01T10:00:00.123456+00:00",
        "sections":{"activity":"visible","programs":"visible","records":"visible","body_weight":"visible"},"stats":null,
        "activity":[],"programs":[{"id":"\(UUID().uuidString.lowercased())","name":"UL","days":[{"id":"\(UUID().uuidString.lowercased())",
        "name":"Upper","exercises":[{"name":"Bench Press","sets":4,"reps_min":6,"reps_max":10}]}]}],
        "records":[{"exercise":"Bench Press","kind":"e1rm","value_kg":120.5,"date":"2026-11-10"}],
        "body_weight":{"latest_kg":82.5,"latest_date":"2026-11-10","series":[{"date":"2026-11-01","kg":83},{"date":"2026-11-10","kg":82.5}]}}
        """
        let view = try #require(try await service(body: body).profileView(of: nil, locale: "en"))
        #expect(view.pendingCount == 2 && view.joinedAt != nil && view.stats == nil)
        #expect(view.programs.first?.days.first?.exercises.first?.repsMax == 10)
        #expect(view.records.first?.kind == .e1rm && view.records.first?.valueKg == 120.5)
        #expect(view.bodyWeight?.series.count == 2 && view.bodyWeight?.latestKg == 82.5)
    }

    @Test func aBlockedOrMissingProfileIsNil() async throws {
        #expect(try await service(body: "null").profileView(of: UUID(), locale: "en") == nil)
    }

    @Test func followCallsTheFollowFunctionsAndReadsTheState() async throws {
        let recorder = Recorder()
        let id = UUID()
        #expect(try await service(body: "\"requested\"", record: recorder).follow(id) == .requested)
        #expect(try await service(body: "\"following\"").follow(id) == .following)
        #expect(recorder.requests.withLock { $0.first?.url?.path } == "/rest/v1/rpc/follow_user")
    }

    @Test func olderServersAreRecognisedAndSavedWithTheLegacyFunction() async throws {
        let missing = service(status: 404, body: #"{"code":"PGRST202","message":"Could not find the function"}"#)
        await #expect(throws: SocialError.unsupported) { _ = try await missing.followList(.followers, of: nil) }

        let recorder = Recorder()
        let legacy = SupabaseSocialService(baseURL: URL(string: "https://x.test")!, anonKey: "a", accessToken: { "t" }) { request in
            recorder.requests.withLock { $0.append(request) }
            if request.url?.path.hasSuffix("update_my_social_profile") == true {
                return (Data(), HTTPURLResponse(url: request.url!, statusCode: 404, httpVersion: nil, headerFields: nil)!)
            }
            let row = #"{"username":"me","display_name":"Me","avatar_emoji":"💪","avatar_color":"ember","is_discoverable":false,"share_score":false}"#
            return (Data(row.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let saved = try await legacy.saveProfile(SocialProfile(username: "me", displayName: "Me"))
        #expect(saved.username == "me" && saved.isPrivate)
        #expect(recorder.requests.withLock { $0.last?.url?.path } == "/rest/v1/rpc/upsert_my_profile")
    }
}

@Suite struct AvatarUploadTests {
    @Test func uploadsAJPEGIntoMyOwnFolderAndReturnsItsPath() async throws {
        let id = UUID()
        let payload = Data(#"{"sub":"\#(id.uuidString.lowercased())"}"#.utf8).base64EncodedString().replacingOccurrences(of: "=", with: "")
        let recorder = Recorder()
        let service = SupabaseSocialService(baseURL: URL(string: "https://x.test")!, anonKey: "a", accessToken: { "h.\(payload).s" }) { request in
            recorder.requests.withLock { $0.append(request) }
            return (Data(), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        let path = try await service.uploadAvatar(Data([0xFF, 0xD8, 0xFF]))
        #expect(path.hasPrefix(id.uuidString.lowercased() + "/") && path.hasSuffix(".jpg"))
        let request = recorder.requests.withLock { $0.last }
        #expect(request?.url?.path == "/storage/v1/object/avatars/\(path)")
        #expect(request?.httpMethod == "POST" && request?.value(forHTTPHeaderField: "Content-Type") == "image/jpeg")
        _ = await service.avatarImage(path: path)
        let download = recorder.requests.withLock { $0.last }
        #expect(download?.url?.path == "/storage/v1/object/authenticated/avatars/\(path)" && download?.httpMethod == "GET")
        #expect(download?.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Bearer ") == true)
    }

    @Test func mascotsFallBackToTheDefaultWhenUnknown() {
        #expect(Mascot.resolved("pink_bunny") == "pink_bunny")
        #expect(Mascot.resolved("gone") == Mascot.defaultID && Mascot.resolved(nil) == Mascot.defaultID)
    }
}

@Suite struct FakeSocialServiceTests {
    private let bob = SocialPerson(id: UUID(), username: "bob", displayName: "Bob", isPrivate: true)
    private let cem = SocialPerson(id: UUID(), username: "cem", displayName: "Cem", isPrivate: false)

    private func fake(following: Set<UUID> = [], incoming: Set<UUID> = []) -> FakeSocialService {
        FakeSocialService(profile: SocialProfile(username: "me", displayName: "Me"), people: [bob, cem], following: following, incoming: incoming)
    }

    @Test func aPrivateAccountTurnsAFollowIntoARequestAnOpenOneFollowsAtOnce() async throws {
        let service = fake()
        #expect(try await service.follow(bob.id) == .requested)
        #expect(try await service.follow(cem.id) == .following)
        #expect(try await service.followList(.following, of: nil).map(\.username) == ["cem"])
        try await service.unfollow(bob.id)
        #expect(try await service.search("bo").first?.iFollow == FollowState.none)
    }

    @Test func blockingRemovesEveryEdgeAndHidesThePerson() async throws {
        let service = fake(following: [bob.id])
        try await service.block(bob.id)
        #expect(try await service.search("bo").isEmpty)
        #expect(try await service.profileView(of: bob.id, locale: "en") == nil)
        await #expect(throws: SocialError.blocked) { try await service.follow(bob.id) }
        #expect(try await service.followList(.following, of: nil).isEmpty)
        try await service.unblock(bob.id)
        #expect(try await service.blockedPeople().isEmpty)
    }

    @Test func goingOpenAcceptsWaitingRequests() async throws {
        let service = fake(incoming: [bob.id])
        #expect(try await service.followList(.requests, of: nil).count == 1)
        _ = try await service.saveProfile(SocialProfile(username: "mina", displayName: "Mina", isPrivate: false))
        #expect(try await service.followList(.requests, of: nil).isEmpty)
        #expect(try await service.followList(.followers, of: nil).map(\.username) == ["bob"])
    }

    @Test func respondingNeedsAWaitingRequest() async throws {
        let service = fake(incoming: [bob.id])
        try await service.respond(to: bob.id, accept: true)
        #expect(try await service.followList(.followers, of: nil).count == 1)
        await #expect(throws: SocialError.notFound) { try await service.respond(to: bob.id, accept: true) }
    }
}

final class Recorder: @unchecked Sendable {
    let requests = Lock<[URLRequest]>([])
}

struct Lock<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private let box: Box
    final class Box { var value: Value; init(_ value: Value) { self.value = value } }
    init(_ value: Value) { box = Box(value) }
    func withLock<T>(_ body: (inout Value) -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body(&box.value)
    }
}
