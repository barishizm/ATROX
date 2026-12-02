import Foundation

/// How I stand towards someone I may follow (`follow_person.i_follow`).
public enum FollowState: String, Codable, Sendable, Equatable {
    /// Not following. Also what a blocked person shows as.
    case none
    /// A private account has my request and has not answered.
    case requested
    case following
}

/// A profile picture: one of the bundled mascots, or the person's own photo (an object path in the `avatars` bucket).
/// A photo wins when both are set; an unknown or missing mascot id falls back to the default mascot.
public struct Avatar: Hashable, Sendable {
    public var mascot: String?
    public var photoPath: String?

    public init(mascot: String? = nil, photoPath: String? = nil) {
        self.mascot = mascot
        self.photoPath = photoPath
    }

    public static let `default` = Avatar(mascot: Mascot.defaultID)
    public static func mascot(_ id: String) -> Avatar { Avatar(mascot: id) }
    public static func photo(_ path: String) -> Avatar { Avatar(photoPath: path) }
}

/// The mascots the app ships (image set `avatar_<id>`). Adding one is an asset plus a line here; the server stores any id.
public enum Mascot {
    public static let all = [
        "cream_lifter", "pink_bunny", "orange_dj", "pink_barbell", "yellow_scout",
        "purple_shaker", "blue_towel", "green_checklist", "purple_sleepy"
    ]
    public static let defaultID = "cream_lifter"
    public static func resolved(_ id: String?) -> String { id.flatMap { all.contains($0) ? $0 : nil } ?? defaultID }
}

/// Who may see one category of my data. `everyone` still means "everyone who can open an open account's profile":
/// a private account never shows anything to people it has not accepted.
public enum SharingLevel: String, CaseIterable, Codable, Sendable, Equatable {
    case off, followers, everyone
}

/// The user's own public profile and sharing choices. Everything shared defaults to off and is an explicit choice.
public struct SocialProfile: Equatable, Sendable {
    public var username: String
    public var displayName: String
    public var bio: String
    public var avatar: Avatar
    public var isDiscoverable: Bool
    /// Private: follow requests wait for approval. Open: anyone who finds the profile follows at once.
    public var isPrivate: Bool
    /// Overall Strength Score and this week's workout count, shown to followers (and anyone on an open account).
    public var sharesScore: Bool
    public var activity: SharingLevel
    public var programs: SharingLevel
    public var records: SharingLevel
    public var bodyWeight: SharingLevel

    public init(
        username: String, displayName: String, bio: String = "", avatar: Avatar = .default,
        isDiscoverable: Bool = false, isPrivate: Bool = true, sharesScore: Bool = false,
        activity: SharingLevel = .off, programs: SharingLevel = .off, records: SharingLevel = .off, bodyWeight: SharingLevel = .off
    ) {
        self.username = username
        self.displayName = displayName
        self.bio = bio
        self.avatar = avatar
        self.isDiscoverable = isDiscoverable
        self.isPrivate = isPrivate
        self.sharesScore = sharesScore
        self.activity = activity
        self.programs = programs
        self.records = records
        self.bodyWeight = bodyWeight
    }
}

/// Someone else, as returned by search, follower lists and invite links. Carries identity and my relation only;
/// everything shared comes from `profileView`.
public struct SocialPerson: Hashable, Identifiable, Sendable {
    public var id: UUID
    public var username: String
    public var displayName: String
    public var bio: String
    public var avatar: Avatar
    public var isPrivate: Bool
    public var iFollow: FollowState
    public var followsMe: Bool
    public var isMe: Bool

    public init(
        id: UUID, username: String, displayName: String, bio: String = "", avatar: Avatar = .default, isPrivate: Bool = true, iFollow: FollowState = .none, followsMe: Bool = false,
        isMe: Bool = false
    ) {
        self.id = id
        self.username = username
        self.displayName = displayName
        self.bio = bio
        self.avatar = avatar
        self.isPrivate = isPrivate
        self.iFollow = iFollow
        self.followsMe = followsMe
        self.isMe = isMe
    }
}

/// Which list `list_follows` returns.
public enum FollowListKind: String, CaseIterable, Sendable {
    case followers, following
    /// People waiting for my approval. Only ever my own.
    case requests
}

/// Whether the viewer may see one section of a profile.
public enum SectionAccess: String, Codable, Sendable, Equatable {
    case visible
    /// Shared with followers and the viewer is not one.
    case locked
    /// Not shared with anyone, or nothing to show.
    case hidden
}

public struct SharedWorkout: Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var startedAt: Date
    public var durationSeconds: Int
    public var exerciseCount: Int
    public var setCount: Int
    public var volumeKg: Int

    public init(id: UUID, name: String, startedAt: Date, durationSeconds: Int, exerciseCount: Int, setCount: Int, volumeKg: Int) {
        self.id = id
        self.name = name
        self.startedAt = startedAt
        self.durationSeconds = durationSeconds
        self.exerciseCount = exerciseCount
        self.setCount = setCount
        self.volumeKg = volumeKg
    }
}

public struct SharedProgramExercise: Hashable, Sendable {
    public var name: String
    public var sets: Int
    public var repsMin: Int?
    public var repsMax: Int?

    public init(name: String, sets: Int, repsMin: Int? = nil, repsMax: Int? = nil) {
        self.name = name
        self.sets = sets
        self.repsMin = repsMin
        self.repsMax = repsMax
    }
}

public struct SharedProgramDay: Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var exercises: [SharedProgramExercise]

    public init(id: UUID, name: String, exercises: [SharedProgramExercise]) {
        self.id = id
        self.name = name
        self.exercises = exercises
    }
}

public struct SharedProgram: Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var days: [SharedProgramDay]

    public init(id: UUID, name: String, days: [SharedProgramDay]) {
        self.id = id
        self.name = name
        self.days = days
    }
}

public struct SharedRecord: Hashable, Sendable {
    public enum Kind: String, Sendable { case weight, e1rm }
    public var exercise: String
    public var kind: Kind
    public var valueKg: Double
    public var date: Date

    public init(exercise: String, kind: Kind, valueKg: Double, date: Date) {
        self.exercise = exercise
        self.kind = kind
        self.valueKg = valueKg
        self.date = date
    }
}

public struct SharedBodyWeight: Hashable, Sendable {
    public struct Point: Hashable, Sendable {
        public var date: Date
        public var kg: Double

        public init(date: Date, kg: Double) {
            self.date = date
            self.kg = kg
        }
    }
    public var latestKg: Double?
    public var latestDate: Date?
    /// Oldest first.
    public var series: [Point]

    public init(latestKg: Double?, latestDate: Date? = nil, series: [Point]) {
        self.latestKg = latestKg
        self.latestDate = latestDate
        self.series = series
    }
}

public struct SharedStats: Hashable, Sendable {
    public var weeklyWorkouts: Int
    public var workoutsTotal: Int
    public var score: Int?
    public var scoreIsProvisional: Bool

    public init(weeklyWorkouts: Int, workoutsTotal: Int = 0, score: Int? = nil, scoreIsProvisional: Bool = false) {
        self.weeklyWorkouts = weeklyWorkouts
        self.workoutsTotal = workoutsTotal
        self.score = score
        self.scoreIsProvisional = scoreIsProvisional
    }
}

/// One profile as the viewer may see it (`profile_view`): the person, the counts, and each section that is visible.
public struct SocialProfileView: Hashable, Sendable {
    public var person: SocialPerson
    public var followersCount: Int
    public var followingCount: Int
    /// Follow requests waiting for me; only on my own profile.
    public var pendingCount: Int
    public var joinedAt: Date?
    /// nil when the viewer may not see the numbers (private account, not following).
    public var stats: SharedStats?
    public var activityAccess: SectionAccess
    public var programsAccess: SectionAccess
    public var recordsAccess: SectionAccess
    public var bodyWeightAccess: SectionAccess
    public var activity: [SharedWorkout]
    public var programs: [SharedProgram]
    public var records: [SharedRecord]
    public var bodyWeight: SharedBodyWeight?

    /// Anything of substance beyond the header is on show.
    public var showsAnything: Bool {
        stats != nil || [activityAccess, programsAccess, recordsAccess, bodyWeightAccess].contains(.visible)
    }

    public init(
        person: SocialPerson,
        followersCount: Int = 0,
        followingCount: Int = 0,
        pendingCount: Int = 0,
        joinedAt: Date? = nil,
        stats: SharedStats? = nil,
        activityAccess: SectionAccess = .hidden,
        programsAccess: SectionAccess = .hidden,
        recordsAccess: SectionAccess = .hidden,
        bodyWeightAccess: SectionAccess = .hidden,
        activity: [SharedWorkout] = [],
        programs: [SharedProgram] = [],
        records: [SharedRecord] = [],
        bodyWeight: SharedBodyWeight? = nil
    ) {
        self.person = person
        self.followersCount = followersCount
        self.followingCount = followingCount
        self.pendingCount = pendingCount
        self.joinedAt = joinedAt
        self.stats = stats
        self.activityAccess = activityAccess
        self.programsAccess = programsAccess
        self.recordsAccess = recordsAccess
        self.bodyWeightAccess = bodyWeightAccess
        self.activity = activity
        self.programs = programs
        self.records = records
        self.bodyWeight = bodyWeight
    }
}

public enum ReportReason: String, CaseIterable, Sendable {
    case inappropriateName = "inappropriate_name"
    case harassment, spam
    case fakeScore = "fake_score"
    case other
}

public enum SocialError: Error, Equatable, Sendable {
    case invalidUsername
    case invalidDisplayName
    case usernameTaken
    case rateLimited
    case blocked
    case profileRequired
    /// The server does not have the follow functions yet (an older deployment).
    case unsupported
    case notFound
    case unauthorized
    case failed
}

/// Ranking tabs (P087). Values are scores, workouts this week, and score change this month.
public enum RankingPeriod: String, CaseIterable, Sendable {
    case score, weekly, month
}

/// One row of the ranking. Only the published score, workout count or change: body weight and lifts are separate,
/// opt-in sections of a profile and never appear here.
public struct RankingEntry: Identifiable, Hashable, Sendable {
    public var id: UUID
    public var rank: Int
    public var username: String
    public var displayName: String
    public var avatar: Avatar
    /// nil when the person does not share a value for this tab.
    public var value: Int?
    public var isProvisional: Bool
    public var isMe: Bool

    public init(
        id: UUID, rank: Int, username: String, displayName: String, avatar: Avatar = .default,
        value: Int?, isProvisional: Bool = false, isMe: Bool = false
    ) {
        self.id = id
        self.rank = rank
        self.username = username
        self.displayName = displayName
        self.avatar = avatar
        self.value = value
        self.isProvisional = isProvisional
        self.isMe = isMe
    }

    /// Competition ranking (1, 1, 3): equal values share a rank, rows without a value come last, names break display ties.
    public static func ranked(_ entries: [RankingEntry]) -> [RankingEntry] {
        let sorted = entries.sorted {
            switch ($0.value, $1.value) {
            case let (lhs?, rhs?) where lhs != rhs: return lhs > rhs
            case (nil, _?): return false
            case (_?, nil): return true
            default: return $0.username < $1.username
            }
        }
        var result: [RankingEntry] = []
        for (index, var entry) in sorted.enumerated() {
            if index > 0, sorted[index - 1].value == entry.value { entry.rank = result[index - 1].rank } else { entry.rank = index + 1 }
            result.append(entry)
        }
        return result
    }
}

/// What the app tells `publish-score`; the server decides whether it is stored.
public struct ScorePublication: Equatable, Sendable {
    public var score: Int
    public var isProvisional: Bool
    public var weeklyWorkouts: Int

    public init(score: Int, isProvisional: Bool, weeklyWorkouts: Int) {
        self.score = score
        self.isProvisional = isProvisional
        self.weeklyWorkouts = weeklyWorkouts
    }
}

/// Followers, following, profiles, blocks and reports. Production: `SupabaseSocialService` (security definer
/// functions); tests and builds without a server use `FakeSocialService`.
public protocol SocialService: Sendable {
    /// The caller's own profile; nil while social is off.
    func myProfile() async throws -> SocialProfile?
    func usernameAvailable(_ username: String) async throws -> Bool
    func saveProfile(_ profile: SocialProfile) async throws -> SocialProfile
    /// "Turn social off": removes the profile and every follow, request and block.
    func deleteProfile() async throws
    func search(_ query: String) async throws -> [SocialPerson]
    /// The person an invite link names: an exact username, found even when they are hidden from search.
    func resolvePerson(_ username: String) async throws -> SocialPerson?
    /// Followers, following or (mine only) requests waiting for approval. `of` is nil for my own lists.
    func followList(_ kind: FollowListKind, of userId: UUID?) async throws -> [SocialPerson]
    /// Follows (open account) or asks (private account). Returns the resulting state.
    @discardableResult func follow(_ userId: UUID) async throws -> FollowState
    /// Unfollows, or withdraws a pending request.
    func unfollow(_ userId: UUID) async throws
    func removeFollower(_ userId: UUID) async throws
    func respond(to followerId: UUID, accept: Bool) async throws
    /// The profile `userId` lets me see; nil `userId` is my own. Nil result: not found or blocked.
    func profileView(of userId: UUID?, locale: String) async throws -> SocialProfileView?
    func blockedPeople() async throws -> [SocialPerson]
    func block(_ userId: UUID) async throws
    func unblock(_ userId: UUID) async throws
    func report(_ userId: UUID, reason: ReportReason, note: String?) async throws
    /// Me and the people I follow, ranked for a tab.
    func ranking(_ period: RankingPeriod) async throws -> [RankingEntry]
    /// Sends my score to `publish-score`. True when the server stored it (false: sharing is off or the values were rejected).
    @discardableResult func publishScore(_ publication: ScorePublication) async throws -> Bool
    /// Stores a JPEG as my profile photo and returns its object path for `Avatar.photoPath`.
    func uploadAvatar(_ jpeg: Data) async throws -> String
    /// Removes one of my old photo objects (best effort after the profile points elsewhere).
    func deleteAvatar(path: String) async throws
    /// The bytes of a profile photo (the bucket is private: the server decides whether I may see it); nil when unavailable.
    func avatarImage(path: String) async -> Data?
}

public extension SocialService {
    func avatarImage(path: String) async -> Data? { nil }
}
