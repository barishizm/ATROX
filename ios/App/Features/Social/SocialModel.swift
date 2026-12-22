import DataKit
import Foundation
import Observation

/// My side of the social layer: the public profile and its sharing choices, my own profile view (counts, sections),
/// people search, follow requests and blocks. Other people's profiles live in `PersonProfileModel`.
@MainActor
@Observable
final class SocialModel {
    enum Phase: Equatable {
        case loading
        case failed
        /// No public profile: the join screen is shown. Nothing is shared.
        case off
        case on
    }

    enum UsernameStatus: Equatable {
        case idle
        case invalid(SocialTextPolicy.UsernameIssue)
        case checking
        case available
        case taken
        /// The server could not be asked.
        case unchecked
    }

    private(set) var phase: Phase = .loading
    private(set) var profile: SocialProfile?
    /// My own profile as the server assembles it (counts and every section); nil until loaded or while offline.
    private(set) var view: SocialProfileView?
    private(set) var requests: [SocialPerson] = []
    private(set) var blocked: [SocialPerson] = []
    private(set) var blockedFailed = false
    private(set) var results: [SocialPerson] = []
    private(set) var usernameStatus: UsernameStatus = .idle
    /// A `Localizable` key for the last failure; cleared by the next successful action.
    private(set) var errorKey: String?
    private(set) var isBusy = false
    private(set) var searched = false
    /// The server could not give me a profile view (offline or an older deployment): the screen still shows what it has.
    private(set) var viewFailed = false
    /// The server predates the follow graph: the profile tab keeps its local layout instead of an empty social one.
    private(set) var viewUnsupported = false

    @ObservationIgnored private let service: any SocialService
    @ObservationIgnored private let languageCode: String

    init(service: any SocialService, languageCode: String = "en") {
        self.service = service
        self.languageCode = languageCode
    }

    /// The service behind this model, for screens that need their own calls (lists, ranking, other profiles).
    var socialService: any SocialService { service }
    var locale: String { languageCode }

    // MARK: Loading

    func load() async {
        if phase != .on { phase = .loading }
        do {
            profile = try await service.myProfile()
            guard profile != nil else {
                view = nil
                requests = []
                phase = .off
                return
            }
            phase = .on
            await loadView()
        } catch {
            if phase == .loading { phase = .failed } else { errorKey = Self.key(error) }
        }
    }

    /// Counts, sections and waiting requests. A failure here keeps the last good view.
    func loadView() async {
        do {
            view = try await service.profileView(of: nil, locale: languageCode)
            viewFailed = view == nil
            viewUnsupported = false
            if (view?.pendingCount ?? 0) > 0 {
                requests = try await service.followList(.requests, of: nil)
            } else {
                requests = []
            }
        } catch {
            viewFailed = true
            if case SocialError.unsupported = error { viewUnsupported = true }
        }
    }

    func loadBlocked() async {
        do {
            blocked = try await service.blockedPeople()
            blockedFailed = false
        } catch {
            blockedFailed = true
        }
    }

    // MARK: Profile

    /// Instant availability feedback: format rules locally, then the server (the caller debounces).
    func checkUsername(_ raw: String) async {
        let name = SocialTextPolicy.canonical(raw)
        if name.isEmpty {
            usernameStatus = .idle
            return
        }
        if let issue = SocialTextPolicy.usernameIssue(name) {
            usernameStatus = .invalid(issue)
            return
        }
        if name == profile?.username {
            usernameStatus = .available
            return
        }
        usernameStatus = .checking
        let available = try? await service.usernameAvailable(name)
        // A newer keystroke may have replaced this answer while the request was in flight.
        guard name == SocialTextPolicy.canonical(raw) else { return }
        usernameStatus = available == true ? .available : (available == false ? .taken : .unchecked)
    }

    /// Saves the identity. A new photo (square JPEG) is uploaded first and replaces the old one only once the profile
    /// points at it; whichever object ends up unused is removed again.
    @discardableResult
    func save(_ draft: SocialProfile, newPhoto: Data? = nil) async -> Bool {
        isBusy = true
        defer { isBusy = false }
        var draft = draft
        let oldPath = profile?.avatar.photoPath
        var uploaded: String?
        do {
            if let newPhoto {
                let path = try await service.uploadAvatar(newPhoto)
                uploaded = path
                draft.avatar = .photo(path)
            }
            profile = try await service.saveProfile(draft)
            errorKey = nil
            phase = .on
            if let oldPath, oldPath != profile?.avatar.photoPath { try? await service.deleteAvatar(path: oldPath) }
            await loadView()
            return true
        } catch {
            if let uploaded { try? await service.deleteAvatar(path: uploaded) }
            errorKey = Self.key(error)
            if case SocialError.usernameTaken = error { usernameStatus = .taken }
            return false
        }
    }

    /// Changes one sharing choice and saves it at once; the previous profile comes back if the server says no.
    func update(_ change: (inout SocialProfile) -> Void) async {
        guard var draft = profile else { return }
        let before = draft
        change(&draft)
        guard draft != before else { return }
        profile = draft
        if await !save(draft) { profile = before }
    }

    /// "Turn social off": deletes the profile and every follow.
    func turnOff() async {
        let photo = profile?.avatar.photoPath
        await perform { try await self.service.deleteProfile() }
        // The photo goes with the profile (nothing points at it any more); a failed delete is swept up with the account.
        if errorKey == nil, let photo { try? await service.deleteAvatar(path: photo) }
        if errorKey == nil {
            profile = nil
            view = nil
            requests = []
            results = []
            phase = .off
        }
    }

    // MARK: Search

    func search(_ query: String) async {
        let text = SocialTextPolicy.canonical(query)
        guard text.count >= 2 else {
            results = []
            searched = false
            return
        }
        do {
            results = try await service.search(text)
            searched = true
            errorKey = nil
        } catch {
            errorKey = Self.key(error)
        }
    }

    /// Follows or asks, or (for someone I follow or asked) lets go; the row in `results` follows along.
    func toggleFollow(_ person: SocialPerson) async {
        await perform {
            switch person.iFollow {
            case .none: _ = try await self.service.follow(person.id)
            case .requested, .following: try await self.service.unfollow(person.id)
            }
        }
        if !results.isEmpty, errorKey == nil { results = (try? await service.search(person.username)) ?? results }
    }

    func respond(to person: SocialPerson, accept: Bool) async {
        await perform { try await self.service.respond(to: person.id, accept: accept) }
        if errorKey == nil { await loadView() }
    }

    func unblock(_ person: SocialPerson) async {
        await perform { try await self.service.unblock(person.id) }
        if errorKey == nil { await loadBlocked() }
    }

    func clearError() { errorKey = nil }

    // MARK: Plumbing

    private func perform(_ work: () async throws -> Void) async {
        isBusy = true
        defer { isBusy = false }
        do {
            try await work()
            errorKey = nil
        } catch {
            errorKey = Self.key(error)
        }
    }

    nonisolated static func key(_ error: Error) -> String {
        switch error as? SocialError {
        case .usernameTaken: "social.error.taken"
        case .invalidUsername: "social.error.username"
        case .invalidDisplayName: "social.error.displayname"
        case .rateLimited: "social.error.rate"
        case .blocked: "social.error.blocked"
        case .unsupported: "social.error.unsupported"
        default: "social.error.generic"
        }
    }
}

/// Another person's profile: resolves a username or id, loads what I may see, and follows, unfollows or blocks.
@MainActor
@Observable
final class PersonProfileModel {
    enum Phase: Equatable {
        case loading
        case failed
        case notFound
        /// I have no public profile yet; joining comes first.
        case needsProfile
        case loaded
    }

    enum Target: Hashable {
        case id(UUID)
        case username(String)
    }

    private(set) var phase: Phase = .loading
    private(set) var view: SocialProfileView?
    private(set) var errorKey: String?
    private(set) var isBusy = false

    let target: Target
    @ObservationIgnored private let service: any SocialService
    @ObservationIgnored private let languageCode: String
    @ObservationIgnored private var resolvedID: UUID?

    init(target: Target, service: any SocialService, languageCode: String) {
        self.target = target
        self.service = service
        self.languageCode = languageCode
        if case .id(let id) = target { resolvedID = id }
    }

    var person: SocialPerson? { view?.person }

    func load() async {
        if view == nil { phase = .loading }
        do {
            if resolvedID == nil, case .username(let name) = target {
                guard try await service.myProfile() != nil else {
                    phase = .needsProfile
                    return
                }
                guard let found = try await service.resolvePerson(name) else {
                    phase = .notFound
                    return
                }
                resolvedID = found.id
            }
            guard let id = resolvedID else { phase = .notFound; return }
            guard let loaded = try await service.profileView(of: id, locale: languageCode) else {
                phase = .notFound
                return
            }
            view = loaded
            phase = .loaded
        } catch {
            if view == nil { phase = .failed } else { errorKey = SocialModel.key(error) }
        }
    }

    /// Follow / ask / unfollow / withdraw the request, then reload so the sections match the new relation.
    func toggleFollow() async {
        guard let person else { return }
        await perform {
            switch person.iFollow {
            case .none: _ = try await self.service.follow(person.id)
            case .requested, .following: try await self.service.unfollow(person.id)
            }
        }
        if errorKey == nil { await load() }
    }

    func removeFollower() async {
        guard let person else { return }
        await perform { try await self.service.removeFollower(person.id) }
        if errorKey == nil { await load() }
    }

    /// True when the block went through (the screen then closes).
    func block() async -> Bool {
        guard let person else { return false }
        await perform { try await self.service.block(person.id) }
        return errorKey == nil
    }

    func report(reason: ReportReason, note: String?) async -> Bool {
        guard let person else { return false }
        await perform { try await self.service.report(person.id, reason: reason, note: note) }
        return errorKey == nil
    }

    func clearError() { errorKey = nil }

    private func perform(_ work: () async throws -> Void) async {
        isBusy = true
        defer { isBusy = false }
        do {
            try await work()
            errorKey = nil
        } catch {
            errorKey = SocialModel.key(error)
        }
    }
}

/// One of the follower / following / requests lists, mine or someone else's.
@MainActor
@Observable
final class FollowListModel {
    private(set) var people: [FollowListKind: [SocialPerson]] = [:]
    private(set) var failed: Set<FollowListKind> = []
    private(set) var loaded: Set<FollowListKind> = []
    private(set) var errorKey: String?

    let owner: UUID?
    @ObservationIgnored private let service: any SocialService

    init(owner: UUID?, service: any SocialService) {
        self.owner = owner
        self.service = service
    }

    func load(_ kind: FollowListKind) async {
        do {
            people[kind] = try await service.followList(kind, of: owner)
            failed.remove(kind)
        } catch {
            if people[kind] == nil { failed.insert(kind) } else { errorKey = SocialModel.key(error) }
        }
        loaded.insert(kind)
    }

    func toggleFollow(_ person: SocialPerson, in kind: FollowListKind) async {
        do {
            switch person.iFollow {
            case .none: _ = try await service.follow(person.id)
            case .requested, .following: try await service.unfollow(person.id)
            }
            errorKey = nil
            await load(kind)
        } catch {
            errorKey = SocialModel.key(error)
        }
    }

    func respond(to person: SocialPerson, accept: Bool) async {
        do {
            try await service.respond(to: person.id, accept: accept)
            errorKey = nil
            await load(.requests)
        } catch {
            errorKey = SocialModel.key(error)
        }
    }

    func removeFollower(_ person: SocialPerson) async {
        do {
            try await service.removeFollower(person.id)
            errorKey = nil
            await load(.followers)
        } catch {
            errorKey = SocialModel.key(error)
        }
    }
}
