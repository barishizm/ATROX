import DataKit
import Foundation

enum ProfileRoute: Hashable, Sendable {
    /// Another person's profile, from a list or from search.
    case person(UUID)
    /// An invite link (`/u/<username>`): resolved to a person when it opens.
    case invite(username: String)
    /// Followers, following or (mine) requests; the owner is nil for my own lists.
    case followList(FollowListKind, UUID?)
    case findPeople
    case ranking
    /// Who sees what.
    case sharing
    case paywall
    case editProfile
    case measurements
    case records
    case settings
    /// Settings > Workout, AI Coach and Privacy.
    case workoutSettings
    case coachSettings
    case privacySettings
    case consentHistory
    case contributionPreview
    case deleteAccount
    case about
    case licenses
    case howItWorks
}
