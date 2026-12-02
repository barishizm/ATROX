import Foundation

/// In-memory social backend for tests, previews and `-uitest-fake-social`.
///
/// It keeps the server's rules that screens depend on: a private account turns a follow into a request, an open
/// one follows at once, blocking removes every edge, and a profile view carries only what the sharing levels allow.
public actor FakeSocialService: SocialService {
    /// Who follows whom, by the other person's id.
    private struct Edges {
        var iFollow: Set<UUID> = []
        var requested: Set<UUID> = []
        var followers: Set<UUID> = []
        /// People who asked to follow me and wait for an answer.
        var incoming: Set<UUID> = []
        var blocked: Set<UUID> = []
    }

    private var profile: SocialProfile?
    private var people: [UUID: SocialPerson]
    private var views: [UUID: SocialProfileView]
    private var edges = Edges()
    private let takenUsernames: Set<String>
    public private(set) var reports: [(userId: UUID, reason: ReportReason, note: String?)] = []
    private var failure: SocialError?
    private var profileViewFailure: SocialError?
    private var published: ScorePublication?
    public private(set) var publishCount = 0

    /// - Parameters:
    ///   - following / followers / incoming: ids of `people` already related to me in that way.
    ///   - views: what `profileView` returns for a person when I may see it (an entry per person; missing = header only).
    public init(
        profile: SocialProfile? = nil, people: [SocialPerson] = [], following: Set<UUID> = [], followers: Set<UUID> = [],
        incoming: Set<UUID> = [], blocked: Set<UUID> = [], views: [UUID: SocialProfileView] = [:], takenUsernames: Set<String> = []
    ) {
        self.profile = profile
        self.people = Dictionary(uniqueKeysWithValues: people.map { ($0.id, $0) })
        self.views = views
        self.takenUsernames = takenUsernames
        edges = Edges(iFollow: following, requested: [], followers: followers, incoming: incoming, blocked: blocked)
    }

    /// Makes every following call throw `error` (nil restores normal behaviour).
    public func setFailure(_ error: SocialError?) { failure = error }
    /// Fails only `profileView`, the way a server without the follow-graph migration does (everything older still works).
    public func setProfileViewFailure(_ error: SocialError?) { profileViewFailure = error }

    public func myProfile() async throws -> SocialProfile? {
        try check()
        return profile
    }

    public func usernameAvailable(_ username: String) async throws -> Bool {
        try check()
        let name = SocialTextPolicy.canonical(username)
        return SocialTextPolicy.usernameIssue(name) == nil && !takenUsernames.contains(name)
            && !people.values.contains { $0.username == name }
    }

    public func saveProfile(_ new: SocialProfile) async throws -> SocialProfile {
        try check()
        var saved = new
        saved.username = SocialTextPolicy.canonical(new.username)
        saved.displayName = new.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        saved.bio = new.bio.trimmingCharacters(in: .whitespacesAndNewlines)
        guard SocialTextPolicy.usernameIssue(saved.username) == nil else { throw SocialError.invalidUsername }
        guard SocialTextPolicy.isDisplayNameValid(saved.displayName) else { throw SocialError.invalidDisplayName }
        if saved.username != profile?.username, !(try await usernameAvailable(saved.username)) { throw SocialError.usernameTaken }
        profile = saved
        // Going open accepts everyone who was waiting.
        if !saved.isPrivate {
            edges.followers.formUnion(edges.incoming)
            edges.incoming = []
        }
        return saved
    }

    public private(set) var uploadedAvatars: [Data] = []
    public private(set) var deletedAvatars: [String] = []

    public func uploadAvatar(_ jpeg: Data) async throws -> String {
        try check()
        uploadedAvatars.append(jpeg)
        return "\(Self.meID.uuidString.lowercased())/\(UUID().uuidString.lowercased()).jpg"
    }

    public func deleteAvatar(path: String) async throws {
        try check()
        deletedAvatars.append(path)
    }

    public func avatarImage(path: String) async -> Data? {
        deletedAvatars.contains(path) ? nil : uploadedAvatars.last
    }

    public func deleteProfile() async throws {
        try check()
        profile = nil
        edges = Edges(blocked: [])
    }

    public func search(_ query: String) async throws -> [SocialPerson] {
        try check()
        let prefix = SocialTextPolicy.canonical(query)
        guard prefix.count >= 2, profile != nil else { return [] }
        return people.values.filter { $0.username.hasPrefix(prefix) && !edges.blocked.contains($0.id) }
            .map(related).sorted { $0.username < $1.username }
    }

    public func resolvePerson(_ username: String) async throws -> SocialPerson? {
        try check()
        let name = SocialTextPolicy.canonical(username)
        guard profile != nil, name != profile?.username else { return nil }
        return people.values.first { $0.username == name && !edges.blocked.contains($0.id) }.map(related)
    }

    public func followList(_ kind: FollowListKind, of userId: UUID?) async throws -> [SocialPerson] {
        try check()
        let ids: Set<UUID>
        if let userId, userId != Self.meID {
            guard let person = people[userId], !edges.blocked.contains(userId),
                  !person.isPrivate || edges.iFollow.contains(userId) else { return [] }
            // Someone else's lists are not modelled beyond "readable or not": the people I know about who follow them.
            ids = kind == .requests ? [] : Set(people.keys).subtracting([userId])
        } else {
            switch kind {
            case .followers: ids = edges.followers
            case .following: ids = edges.iFollow
            case .requests: ids = edges.incoming
            }
        }
        return ids.compactMap { people[$0] }.map(related).sorted { $0.username < $1.username }
    }

    @discardableResult
    public func follow(_ userId: UUID) async throws -> FollowState {
        try check()
        guard profile != nil, let person = people[userId] else { throw SocialError.profileRequired }
        if edges.blocked.contains(userId) { throw SocialError.blocked }
        if edges.iFollow.contains(userId) { return .following }
        if person.isPrivate {
            edges.requested.insert(userId)
            return .requested
        }
        edges.iFollow.insert(userId)
        return .following
    }

    public func unfollow(_ userId: UUID) async throws {
        try check()
        edges.iFollow.remove(userId)
        edges.requested.remove(userId)
    }

    public func removeFollower(_ userId: UUID) async throws {
        try check()
        edges.followers.remove(userId)
    }

    public func respond(to followerId: UUID, accept: Bool) async throws {
        try check()
        guard edges.incoming.remove(followerId) != nil else { throw SocialError.notFound }
        if accept { edges.followers.insert(followerId) }
    }

    public func profileView(of userId: UUID?, locale: String) async throws -> SocialProfileView? {
        try check()
        if let profileViewFailure { throw profileViewFailure }
        guard let userId, userId != Self.meID else {
            guard let profile else { return nil }
            let me = SocialPerson(
                id: Self.meID, username: profile.username, displayName: profile.displayName, bio: profile.bio,
                avatar: profile.avatar, isPrivate: profile.isPrivate, isMe: true
            )
            return SocialProfileView(
                person: me, followersCount: edges.followers.count, followingCount: edges.iFollow.count,
                pendingCount: edges.incoming.count, stats: SharedStats(weeklyWorkouts: published?.weeklyWorkouts ?? 0, score: published?.score),
                activityAccess: .visible, programsAccess: .visible, recordsAccess: .visible, bodyWeightAccess: .visible
            )
        }
        guard let person = people[userId], !edges.blocked.contains(userId) else { return nil }
        var view = views[userId] ?? SocialProfileView(person: person)
        view.person = related(person)
        return view
    }

    public func blockedPeople() async throws -> [SocialPerson] {
        try check()
        return edges.blocked.compactMap { people[$0] }.sorted { $0.username < $1.username }
    }

    public func block(_ userId: UUID) async throws {
        try check()
        guard people[userId] != nil else { throw SocialError.notFound }
        edges.blocked.insert(userId)
        edges.iFollow.remove(userId)
        edges.requested.remove(userId)
        edges.followers.remove(userId)
        edges.incoming.remove(userId)
    }

    public func unblock(_ userId: UUID) async throws {
        try check()
        edges.blocked.remove(userId)
    }

    public func report(_ userId: UUID, reason: ReportReason, note: String?) async throws {
        try check()
        reports.append((userId, reason, note))
    }

    public func ranking(_ period: RankingPeriod) async throws -> [RankingEntry] {
        try check()
        guard let profile else { return [] }
        var entries: [RankingEntry] = []
        let mine: Int? = switch period {
        case .score: profile.sharesScore ? published?.score : nil
        case .weekly: published?.weeklyWorkouts
        case .month: profile.sharesScore && published != nil ? 0 : nil
        }
        entries.append(RankingEntry(
            id: Self.meID, rank: 0, username: profile.username, displayName: profile.displayName, avatar: profile.avatar,
            value: mine, isProvisional: period == .score && published?.isProvisional == true, isMe: true
        ))
        for id in edges.iFollow {
            guard let person = people[id] else { continue }
            let stats = views[id]?.stats
            let value: Int? = switch period {
            case .score: stats?.score
            case .weekly: stats?.weeklyWorkouts
            case .month: stats?.score == nil ? nil : 0
            }
            entries.append(RankingEntry(
                id: person.id, rank: 0, username: person.username, displayName: person.displayName, avatar: person.avatar,
                value: value, isProvisional: period == .score && stats?.scoreIsProvisional == true
            ))
        }
        return RankingEntry.ranked(entries)
    }

    @discardableResult
    public func publishScore(_ publication: ScorePublication) async throws -> Bool {
        try check()
        publishCount += 1
        // Like the server: with no profile or sharing off nothing is stored.
        guard let profile, profile.sharesScore else { return false }
        published = publication
        return true
    }

    /// The id the fake uses for the signed-in user's own rows.
    public static let meID = UUID(uuidString: "00000000-0000-0000-0000-00000000000E")!

    /// `person` with my current relation to them filled in.
    private func related(_ person: SocialPerson) -> SocialPerson {
        var result = person
        result.iFollow = edges.iFollow.contains(person.id) ? .following : (edges.requested.contains(person.id) ? .requested : .none)
        result.followsMe = edges.followers.contains(person.id)
        return result
    }

    private func check() throws {
        if let failure { throw failure }
    }
}

extension SocialProfileView {
    /// A profile with nothing but the header: what a private account shows people it has not accepted.
    public init(person: SocialPerson) {
        self.init(person: person, followersCount: 0, followingCount: 0)
    }
}
