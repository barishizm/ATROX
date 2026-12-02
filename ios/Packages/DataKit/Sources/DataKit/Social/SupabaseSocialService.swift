import Foundation

/// `SocialService` over the P085 security definer functions (`/rest/v1/rpc/...`) with the user's session token.
/// Every function checks `auth.uid()` itself, so nothing here can act for someone else.
public struct SupabaseSocialService: SocialService {
    public typealias Fetch = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private let baseURL: URL
    private let anonKey: String
    private let accessToken: SupabaseRemoteStore.AccessToken
    private let fetch: Fetch

    public init(configuration: SupabaseConfiguration, accessToken: @escaping SupabaseRemoteStore.AccessToken, session: URLSession = .shared) {
        self.init(baseURL: configuration.url, anonKey: configuration.anonKey, accessToken: accessToken) { try await session.data(for: $0) }
    }

    init(baseURL: URL, anonKey: String, accessToken: @escaping SupabaseRemoteStore.AccessToken, fetch: @escaping Fetch) {
        self.baseURL = baseURL
        self.anonKey = anonKey
        self.accessToken = accessToken
        self.fetch = fetch
    }

    public func myProfile() async throws -> SocialProfile? {
        // RLS lets the owner read their own row; an empty array means social is off.
        let me = try await currentUserID()
        let full = "username,display_name,bio,avatar_mascot,avatar_photo,is_discoverable,is_private,share_score,"
            + "share_activity,share_programs,share_records,share_body_weight"
        let legacy = "username,display_name,is_discoverable,share_score"
        for columns in [full, legacy] {
            var components = URLComponents(url: baseURL.appendingPathComponent("rest/v1/public_profiles"), resolvingAgainstBaseURL: false)
            components?.queryItems = [
                URLQueryItem(name: "select", value: columns),
                URLQueryItem(name: "user_id", value: "eq.\(me.uuidString.lowercased())")
            ]
            guard let url = components?.url else { throw SocialError.failed }
            do {
                let data = try await perform(try await request("GET", url: url, body: nil))
                return try Self.decode([ProfileRow].self, data).first?.profile
            } catch SocialError.unsupported where columns == full {
                // An older server without the follow columns (a 400/404 on the select): read what it has.
                continue
            } catch SocialError.failed where columns == full {
                continue
            }
        }
        throw SocialError.failed
    }

    public func usernameAvailable(_ username: String) async throws -> Bool {
        let data = try await rpc("username_available", ["p_username": SocialTextPolicy.canonical(username)])
        return (try? JSONDecoder().decode(Bool.self, from: data)) ?? false
    }

    public func saveProfile(_ profile: SocialProfile) async throws -> SocialProfile {
        let body: [String: Any] = [
            "p_username": SocialTextPolicy.canonical(profile.username),
            "p_display_name": profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines),
            "p_bio": profile.bio.trimmingCharacters(in: .whitespacesAndNewlines),
            // Kept for the older clients that still draw an emoji; the app itself shows the mascot or the photo.
            "p_avatar_emoji": "💪",
            "p_avatar_color": "ember",
            "p_avatar_mascot": profile.avatar.photoPath == nil ? (profile.avatar.mascot ?? "") : "",
            "p_avatar_photo": profile.avatar.photoPath ?? "",
            "p_is_discoverable": profile.isDiscoverable,
            "p_is_private": profile.isPrivate,
            "p_share_score": profile.sharesScore,
            "p_share_activity": profile.activity.rawValue,
            "p_share_programs": profile.programs.rawValue,
            "p_share_records": profile.records.rawValue,
            "p_share_body_weight": profile.bodyWeight.rawValue
        ]
        let data: Data
        do {
            data = try await rpc("update_my_social_profile", body)
        } catch SocialError.unsupported {
            // An older server: identity and the two original switches only.
            data = try await rpc("upsert_my_profile", [
                "p_username": body["p_username"] as Any, "p_display_name": body["p_display_name"] as Any,
                "p_avatar_emoji": "💪", "p_avatar_color": "ember",
                "p_is_discoverable": profile.isDiscoverable, "p_share_score": profile.sharesScore
            ])
        }
        guard let row = try? JSONDecoder().decode(ProfileRow.self, from: data) else { throw SocialError.failed }
        return row.profile
    }

    public func uploadAvatar(_ jpeg: Data) async throws -> String {
        let me = try await currentUserID().uuidString.lowercased()
        let path = "\(me)/\(UUID().uuidString.lowercased()).jpg"
        let url = baseURL.appendingPathComponent("storage/v1/object/avatars/\(path)")
        var request = try await request("POST", url: url, body: jpeg)
        request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        request.setValue("false", forHTTPHeaderField: "x-upsert")
        request.setValue("max-age=31536000", forHTTPHeaderField: "cache-control")
        request.timeoutInterval = 60
        _ = try await perform(request)
        return path
    }

    public func deleteAvatar(path: String) async throws {
        let url = baseURL.appendingPathComponent("storage/v1/object/avatars/\(path)")
        _ = try await perform(try await request("DELETE", url: url, body: nil))
    }

    /// Authenticated download: the bucket is private and its read policy checks follows and blocks.
    public func avatarImage(path: String) async -> Data? {
        let url = baseURL.appendingPathComponent("storage/v1/object/authenticated/avatars/\(path)")
        guard let request = try? await request("GET", url: url, body: nil) else { return nil }
        return try? await perform(request)
    }

    public func deleteProfile() async throws { _ = try await rpc("delete_my_profile", [:]) }

    public func search(_ query: String) async throws -> [SocialPerson] {
        try Self.decode([FollowRow].self, try await rpc("search_people", ["p_query": SocialTextPolicy.canonical(query)])).map(\.person)
    }

    public func resolvePerson(_ username: String) async throws -> SocialPerson? {
        let data = try await rpc("resolve_person", ["p_username": SocialTextPolicy.canonical(username)])
        return try Self.decode([FollowRow].self, data).first?.person
    }

    public func followList(_ kind: FollowListKind, of userId: UUID?) async throws -> [SocialPerson] {
        var body: [String: Any] = ["p_kind": kind.rawValue]
        if let userId { body["p_user"] = Self.id(userId) }
        return try Self.decode([FollowRow].self, try await rpc("list_follows", body)).map(\.person)
    }

    @discardableResult
    public func follow(_ userId: UUID) async throws -> FollowState {
        let data = try await rpc("follow_user", ["p_target": Self.id(userId)])
        let value = (try? JSONDecoder().decode(String.self, from: data)) ?? ""
        return value == "following" ? .following : .requested
    }

    public func unfollow(_ userId: UUID) async throws { _ = try await rpc("unfollow_user", ["p_target": Self.id(userId)]) }
    public func removeFollower(_ userId: UUID) async throws { _ = try await rpc("remove_follower", ["p_follower": Self.id(userId)]) }

    public func respond(to followerId: UUID, accept: Bool) async throws {
        _ = try await rpc("respond_follow_request", ["p_follower": Self.id(followerId), "p_accept": accept])
    }

    public func profileView(of userId: UUID?, locale: String) async throws -> SocialProfileView? {
        var body: [String: Any] = ["p_locale": locale]
        if let userId { body["p_user"] = Self.id(userId) }
        let data = try await rpc("profile_view", body)
        if (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) is NSNull { return nil }
        return try Self.decode(ViewRow.self, data).view
    }

    public func blockedPeople() async throws -> [SocialPerson] {
        // `list_social` still reports my blocks (they live in the friendships table); nothing else from it is used.
        try Self.decode([LegacyRow].self, try await rpc("list_social", [:])).filter { $0.relation == "blocked" }.map(\.person)
    }

    public func block(_ userId: UUID) async throws { _ = try await rpc("block_user", ["p_other": Self.id(userId)]) }
    public func unblock(_ userId: UUID) async throws { _ = try await rpc("unblock_user", ["p_other": Self.id(userId)]) }

    public func report(_ userId: UUID, reason: ReportReason, note: String?) async throws {
        var body: [String: Any] = ["p_reported": Self.id(userId), "p_reason": reason.rawValue]
        if let note, !note.isEmpty { body["p_note"] = note }
        _ = try await rpc("report_user", body)
    }

    public func ranking(_ period: RankingPeriod) async throws -> [RankingEntry] {
        let body = ["p_period": period.rawValue]
        let data: Data
        do { data = try await rpc("follow_leaderboard", body) } catch SocialError.unsupported { data = try await rpc("friends_leaderboard", body) }
        return try Self.decode([RankRow].self, data).map(\.entry)
    }

    @discardableResult
    public func publishScore(_ publication: ScorePublication) async throws -> Bool {
        let body: [String: Any] = [
            "overall_score": publication.score, "provisional": publication.isProvisional, "weekly_workouts": publication.weeklyWorkouts
        ]
        let url = baseURL.appendingPathComponent("functions/v1/publish-score")
        let data = try await perform(try await request("POST", url: url, body: try JSONSerialization.data(withJSONObject: body)))
        return (try? JSONDecoder().decode(PublishResult.self, from: data))?.published ?? false
    }

    // MARK: Wire rows

    private struct PublishResult: Decodable { let published: Bool }

    private struct RankRow: Decodable {
        let rank: Int
        let userId: UUID
        let username: String
        let displayName: String
        let avatarMascot: String?
        let avatarPhoto: String?
        let value: Int?
        let provisional: Bool?
        let isMe: Bool

        enum CodingKeys: String, CodingKey {
            case rank, userId = "user_id", username, displayName = "display_name", avatarMascot = "avatar_mascot"
            case avatarPhoto = "avatar_photo", value, provisional, isMe = "is_me"
        }

        var entry: RankingEntry {
            RankingEntry(
                id: userId, rank: rank, username: username, displayName: displayName, avatar: Avatar(mascot: avatarMascot, photoPath: avatarPhoto),
                    value: value, isProvisional: provisional ?? false, isMe: isMe
            )
        }
    }

    private struct ProfileRow: Decodable {
        let username: String
        let displayName: String
        let bio: String?
        let avatarMascot: String?
        let avatarPhoto: String?
        let isDiscoverable: Bool
        let isPrivate: Bool?
        let shareScore: Bool
        let shareActivity: String?
        let shareProgramsRaw: String?
        let shareRecordsRaw: String?
        let shareBodyWeightRaw: String?

        enum CodingKeys: String, CodingKey {
            case username, displayName = "display_name", bio, avatarMascot = "avatar_mascot", avatarPhoto = "avatar_photo"
            case isDiscoverable = "is_discoverable", isPrivate = "is_private", shareScore = "share_score"
            case shareActivity = "share_activity", shareProgramsRaw = "share_programs"
            case shareRecordsRaw = "share_records", shareBodyWeightRaw = "share_body_weight"
        }

        var profile: SocialProfile {
            SocialProfile(
                username: username, displayName: displayName, bio: bio ?? "", avatar: Avatar(mascot: avatarMascot, photoPath: avatarPhoto),
                    isDiscoverable: isDiscoverable,
                isPrivate: isPrivate ?? true, sharesScore: shareScore,
                activity: shareActivity.flatMap(SharingLevel.init(rawValue:)) ?? .off,
                programs: shareProgramsRaw.flatMap(SharingLevel.init(rawValue:)) ?? .off,
                records: shareRecordsRaw.flatMap(SharingLevel.init(rawValue:)) ?? .off,
                bodyWeight: shareBodyWeightRaw.flatMap(SharingLevel.init(rawValue:)) ?? .off
            )
        }
    }

    /// `follow_person`.
    private struct FollowRow: Decodable {
        let userId: UUID
        let username: String
        let displayName: String
        let avatarMascot: String?
        let avatarPhoto: String?
        let bio: String?
        let isPrivate: Bool?
        let iFollow: String
        let followsMe: Bool
        let isMe: Bool

        enum CodingKeys: String, CodingKey {
            case userId = "user_id", username, displayName = "display_name", avatarMascot = "avatar_mascot"
            case avatarPhoto = "avatar_photo", bio, isPrivate = "is_private", iFollow = "i_follow", followsMe = "follows_me", isMe = "is_me"
        }

        var person: SocialPerson {
            SocialPerson(
                id: userId, username: username, displayName: displayName, bio: bio ?? "", avatar: Avatar(mascot: avatarMascot,
                    photoPath: avatarPhoto), isPrivate: isPrivate ?? true,
                iFollow: FollowState(rawValue: iFollow) ?? .none, followsMe: followsMe, isMe: isMe
            )
        }
    }

    /// `social_person`, the older shape `list_social` still returns.
    private struct LegacyRow: Decodable {
        let userId: UUID
        let username: String
        let displayName: String
        let avatarMascot: String?
        let avatarPhoto: String?
        let relation: String

        enum CodingKeys: String, CodingKey {
            case userId = "user_id", username, displayName = "display_name", avatarMascot = "avatar_mascot"
            case avatarPhoto = "avatar_photo", relation
        }

        var person: SocialPerson {
            SocialPerson(
                id: userId, username: username, displayName: displayName, avatar: Avatar(mascot: avatarMascot, photoPath: avatarPhoto)
            )
        }
    }

    /// `profile_view` jsonb.
    private struct ViewRow: Decodable {
        struct Sections: Decodable {
            let activity: SectionAccess
            let programs: SectionAccess
            let records: SectionAccess
            let bodyWeight: SectionAccess
            enum CodingKeys: String, CodingKey { case activity, programs, records, bodyWeight = "body_weight" }
        }
        struct Stats: Decodable {
            let weeklyWorkouts: Int
            let workoutsTotal: Int
            let score: Int?
            let scoreProvisional: Bool?
            enum CodingKeys: String, CodingKey {
                case weeklyWorkouts = "weekly_workouts", workoutsTotal = "workouts_total", score, scoreProvisional = "score_provisional"
            }
        }
        struct Workout: Decodable {
            let id: UUID
            let name: String
            let startedAt: String
            let durationSeconds: Int?
            let exerciseCount: Int
            let setCount: Int
            let volumeKg: Int
            enum CodingKeys: String, CodingKey {
                case id, name, startedAt = "started_at", durationSeconds = "duration_seconds"
                case exerciseCount = "exercise_count", setCount = "set_count", volumeKg = "volume_kg"
            }
        }
        struct Exercise: Decodable {
            let name: String
            let sets: Int
            let repsMin: Int?
            let repsMax: Int?
            enum CodingKeys: String, CodingKey { case name, sets, repsMin = "reps_min", repsMax = "reps_max" }
        }
        struct Day: Decodable { let id: UUID; let name: String; let exercises: [Exercise] }
        struct Program: Decodable { let id: UUID; let name: String; let days: [Day] }
        struct Record: Decodable {
            let exercise: String
            let kind: String
            let valueKg: Double
            let date: String
            enum CodingKeys: String, CodingKey { case exercise, kind, valueKg = "value_kg", date }
        }
        struct Point: Decodable { let date: String; let kg: Double }
        struct Weight: Decodable {
            let latestKg: Double?
            let latestDate: String?
            let series: [Point]
            enum CodingKeys: String, CodingKey { case latestKg = "latest_kg", latestDate = "latest_date", series }
        }

        let userId: UUID
        let username: String
        let displayName: String
        let bio: String?
        let avatarMascot: String?
        let avatarPhoto: String?
        let isPrivate: Bool
        let isMe: Bool
        let iFollow: String
        let followsMe: Bool
        let followersCount: Int
        let followingCount: Int
        let pendingCount: Int?
        let joinedAt: String?
        let sections: Sections
        let stats: Stats?
        let activity: [Workout]?
        let programs: [Program]?
        let records: [Record]?
        let bodyWeight: Weight?

        enum CodingKeys: String, CodingKey {
            case userId = "user_id", username, displayName = "display_name", bio, avatarMascot = "avatar_mascot"
            case avatarPhoto = "avatar_photo", isPrivate = "is_private", isMe = "is_me", iFollow = "i_follow"
            case followsMe = "follows_me", followersCount = "followers_count", followingCount = "following_count"
            case pendingCount = "pending_count", joinedAt = "joined_at", sections, stats, activity, programs, records
            case bodyWeight = "body_weight"
        }

        var view: SocialProfileView {
            let person = SocialPerson(
                id: userId, username: username, displayName: displayName, bio: bio ?? "", avatar: Avatar(mascot: avatarMascot,
                    photoPath: avatarPhoto), isPrivate: isPrivate,
                iFollow: FollowState(rawValue: iFollow) ?? .none, followsMe: followsMe, isMe: isMe
            )
            return SocialProfileView(
                person: person, followersCount: followersCount, followingCount: followingCount, pendingCount: pendingCount ?? 0,
                joinedAt: joinedAt.flatMap(SupabaseSocialService.timestamp),
                stats: stats.map { SharedStats(weeklyWorkouts: $0.weeklyWorkouts, workoutsTotal: $0.workoutsTotal, score: $0.score,
                    scoreIsProvisional: $0.scoreProvisional ?? false) },
                activityAccess: sections.activity, programsAccess: sections.programs, recordsAccess: sections.records,
                bodyWeightAccess: sections.bodyWeight,
                activity: (activity ?? []).compactMap { w in
                    SupabaseSocialService.timestamp(w.startedAt).map {
                        SharedWorkout(id: w.id, name: w.name, startedAt: $0, durationSeconds: w.durationSeconds ?? 0, exerciseCount: w.exerciseCount,
                            setCount: w.setCount, volumeKg: w.volumeKg)
                    }
                },
                programs: (programs ?? []).map { program in
                    SharedProgram(id: program.id, name: program.name, days: program.days.map { day in
                        SharedProgramDay(id: day.id, name: day.name, exercises: day.exercises.map {
                            SharedProgramExercise(name: $0.name, sets: $0.sets, repsMin: $0.repsMin, repsMax: $0.repsMax)
                        })
                    })
                },
                records: (records ?? []).compactMap { record in
                    guard let kind = SharedRecord.Kind(rawValue: record.kind), let date = SupabaseSocialService.day(record.date) else { return nil }
                    return SharedRecord(exercise: record.exercise, kind: kind, valueKg: record.valueKg, date: date)
                },
                bodyWeight: bodyWeight.map { weight in
                    SharedBodyWeight(
                        latestKg: weight.latestKg, latestDate: weight.latestDate.flatMap(SupabaseSocialService.day),
                        series: weight.series.compactMap { point in SupabaseSocialService.day(point.date).map { .init(date: $0, kg: point.kg) } }
                    )
                }
            )
        }
    }

    /// A Postgres timestamp as JSON: with or without fractional seconds.
    static func timestamp(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return plain.date(from: text) ?? fractional.date(from: text)
    }

    /// A `date` column (`2026-11-10`) at noon UTC, so it keeps its calendar day in every time zone.
    static func day(_ text: String) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    // MARK: HTTP

    private static func id(_ uuid: UUID) -> String { uuid.uuidString.lowercased() }

    private static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
        do { return try JSONDecoder().decode(type, from: data) } catch { throw SocialError.failed }
    }

    private func currentUserID() async throws -> UUID {
        guard let token = await accessToken(), let id = Self.subject(of: token) else { throw SocialError.unauthorized }
        return id
    }

    /// The `sub` claim of the session JWT (the signed-in user's id).
    static func subject(of jwt: String) -> UUID? {
        let parts = jwt.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var base64 = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 { base64 += "=" }
        guard let data = Data(base64Encoded: base64),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sub = object["sub"] as? String else { return nil }
        return UUID(uuidString: sub)
    }

    private func rpc(_ function: String, _ arguments: [String: Any]) async throws -> Data {
        let body = try JSONSerialization.data(withJSONObject: arguments)
        let url = baseURL.appendingPathComponent("rest/v1/rpc/\(function)")
        return try await perform(try await request("POST", url: url, body: body))
    }

    private func request(_ method: String, url: URL, body: Data?) async throws -> URLRequest {
        guard let token = await accessToken() else { throw SocialError.unauthorized }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 20
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        return request
    }

    private func perform(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do { (data, response) = try await fetch(request) } catch { throw SocialError.failed }
        guard let http = response as? HTTPURLResponse else { throw SocialError.failed }
        guard (200..<300).contains(http.statusCode) else { throw Self.error(status: http.statusCode, body: data) }
        return data
    }

    /// PostgREST puts the `raise exception` text in `message`.
    static func error(status: Int, body: Data) -> SocialError {
        let message = (try? JSONSerialization.jsonObject(with: body) as? [String: Any])?["message"] as? String ?? ""
        switch message {
        case "invalid_username": return .invalidUsername
        case "invalid_display_name": return .invalidDisplayName
        case "username_taken": return .usernameTaken
        case "rate_limited": return .rateLimited
        case "blocked": return .blocked
        case "profile_required": return .profileRequired
        case "no_such_request": return .notFound
        case "invalid_bio": return .invalidDisplayName
        case "invalid_avatar": return .failed
        default: break
        }
        switch status {
        case 401, 403: return .unauthorized
        // PostgREST answers 404 (PGRST202) for a function the server does not have yet.
        case 404: return .unsupported
        case 429: return .rateLimited
        default: return .failed
        }
    }
}
