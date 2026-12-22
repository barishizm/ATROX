import DataKit
import Foundation
import Testing

@testable import ATROX

@MainActor
@Suite struct SocialModelTests {
    private let bob = SocialPerson(id: UUID(), username: "bob_lifts", displayName: "Bob", isPrivate: false)
    private let carol = SocialPerson(id: UUID(), username: "carol", displayName: "Carol", isPrivate: true)
    private let me = SocialProfile(username: "me_lifts", displayName: "Me")

    private func model(profile: SocialProfile? = nil, incoming: Set<UUID> = []) -> SocialModel {
        SocialModel(service: FakeSocialService(profile: profile, people: [bob, carol], incoming: incoming))
    }

    @Test func aServerWithoutTheFollowGraphKeepsTheProfileUsable() async {
        let service = FakeSocialService(profile: me, people: [bob])
        await service.setProfileViewFailure(.unsupported)
        let model = SocialModel(service: service)
        await model.load()
        #expect(model.phase == .on)
        #expect(model.view == nil && model.viewFailed && model.viewUnsupported)
        await service.setProfileViewFailure(nil)
        await model.loadView()
        #expect(model.view != nil && !model.viewUnsupported)
    }

    @Test func startsOffWithoutProfile() async {
        let model = model()
        await model.load()
        #expect(model.phase == .off)
        #expect(model.view == nil)
    }

    @Test func serviceFailureOnFirstLoadShowsFailedState() async {
        let service = FakeSocialService()
        await service.setFailure(.failed)
        let model = SocialModel(service: service)
        await model.load()
        #expect(model.phase == .failed)
    }

    @Test func joiningStartsPrivateWithNothingShared() async {
        let model = model(incoming: [carol.id])
        await model.load()
        await model.checkUsername("Me_Lifts")
        #expect(model.usernameStatus == .available)
        #expect(await model.save(SocialProfile(username: "Me_Lifts", displayName: " Me ")))
        #expect(model.phase == .on)
        let profile = model.profile
        #expect(profile?.username == "me_lifts")
        #expect(profile?.isPrivate == true && profile?.isDiscoverable == false && profile?.sharesScore == false)
        #expect(profile?.activity == .off && profile?.programs == .off && profile?.records == .off && profile?.bodyWeight == .off)
        #expect(model.view?.pendingCount == 1)
        #expect(model.requests.map(\.username) == ["carol"])
    }

    @Test func sharingChangesSaveAtOnceAndRollBackOnFailure() async throws {
        let service = FakeSocialService(profile: me, people: [bob])
        let model = SocialModel(service: service)
        await model.load()
        await model.update { $0.programs = .followers }
        #expect(model.profile?.programs == .followers)
        #expect(try await service.myProfile()?.programs == .followers)
        await service.setFailure(.rateLimited)
        await model.update { $0.bodyWeight = .everyone }
        #expect(model.profile?.bodyWeight == .off)
        #expect(model.errorKey == "social.error.rate")
    }

    @Test func usernameFeedbackIsInstantForBadNamesAndAsksTheServerForGoodOnes() async {
        let model = SocialModel(service: FakeSocialService(takenUsernames: ["alice"]))
        await model.checkUsername("")
        #expect(model.usernameStatus == .idle)
        await model.checkUsername("ab")
        #expect(model.usernameStatus == .invalid(.tooShort))
        await model.checkUsername("admin")
        #expect(model.usernameStatus == .invalid(.reserved))
        await model.checkUsername("alice")
        #expect(model.usernameStatus == .taken)
    }

    @Test func whatTheServerCouldNotAnswerIsSaidAndCanBeAskedAgain() async throws {
        let service = FakeSocialService(profile: me, people: [bob])
        let model = SocialModel(service: service)
        await model.load()
        try await service.block(bob.id)
        await service.setFailure(.rateLimited)
        await model.checkUsername("new_name")
        await model.loadBlocked()
        #expect(model.usernameStatus == .unchecked)
        #expect(model.blockedFailed, "not: nobody is blocked")
        await service.setFailure(nil)
        await model.checkUsername("new_name")
        await model.loadBlocked()
        #expect(model.usernameStatus == .available)
        #expect(!model.blockedFailed && model.blocked.map(\.username) == ["bob_lifts"])
    }

    @Test func searchFollowAndApproveFlow() async {
        let model = model(profile: me, incoming: [carol.id])
        await model.load()
        await model.search("bob")
        #expect(model.results.first?.iFollow == FollowState.none)
        await model.toggleFollow(model.results[0])
        #expect(model.results.first?.iFollow == .following)
        await model.respond(to: carol, accept: true)
        #expect(model.view?.followersCount == 1)
        #expect(model.requests.isEmpty)
    }

    @Test func blockingListsInBlockedAndUnblocking() async throws {
        let service = FakeSocialService(profile: me, people: [bob])
        let model = SocialModel(service: service)
        await model.load()
        try await service.block(bob.id)
        await model.loadBlocked()
        #expect(model.blocked.map(\.username) == ["bob_lifts"])
        await model.unblock(bob)
        #expect(model.blocked.isEmpty)
    }

    @Test func turningSocialOffDeletesEverything() async {
        let model = model(profile: me, incoming: [carol.id])
        await model.load()
        await model.respond(to: carol, accept: true)
        await model.turnOff()
        #expect(model.phase == .off)
        #expect(model.profile == nil)
        #expect(model.view == nil)
    }
}

@MainActor
@Suite struct PersonProfileModelTests {
    private let me = SocialProfile(username: "me_lifts", displayName: "Me")
    private let bob = SocialPerson(id: UUID(), username: "bob", displayName: "Bob", isPrivate: true)

    private func service(following: Set<UUID> = [], view: SocialProfileView? = nil) -> FakeSocialService {
        FakeSocialService(profile: me, people: [bob], following: following, views: view.map { [bob.id: $0] } ?? [:])
    }

    @Test func aPrivateProfileOffersARequestAndShowsOnlyTheHeader() async {
        let model = PersonProfileModel(target: .id(bob.id), service: service(), languageCode: "en")
        await model.load()
        #expect(model.phase == .loaded)
        #expect(model.view?.showsAnything == false)
        await model.toggleFollow()
        #expect(model.person?.iFollow == .requested)
        await model.toggleFollow()
        #expect(model.person?.iFollow == FollowState.none)
    }

    @Test func followedProfilesShowTheSharedSections() async {
        let shared = SocialProfileView(
            person: bob, stats: SharedStats(weeklyWorkouts: 3), activityAccess: .visible, programsAccess: .locked,
            activity: [SharedWorkout(id: UUID(), name: "Upper", startedAt: .now, durationSeconds: 3600, exerciseCount: 5, setCount: 18, volumeKg: 5400)]
        )
        let model = PersonProfileModel(target: .id(bob.id), service: service(following: [bob.id], view: shared), languageCode: "en")
        await model.load()
        #expect(model.person?.iFollow == .following)
        #expect(model.view?.activity.count == 1)
        #expect(model.view?.programsAccess == .locked)
        #expect(model.view?.showsAnything == true)
    }

    @Test func inviteLinksResolveHiddenPeopleAndEdgeCases() async {
        let hidden = SocialPerson(id: UUID(), username: "hidden_one", displayName: "Hidden")
        let found = PersonProfileModel(target: .username("Hidden_One"), service: FakeSocialService(profile: me, people: [hidden]), languageCode: "tr")
        await found.load()
        #expect(found.phase == .loaded && found.person?.username == "hidden_one")

        let missing = PersonProfileModel(target: .username("nobody_here"), service: FakeSocialService(profile: me), languageCode: "en")
        await missing.load()
        #expect(missing.phase == .notFound)

        let signedOut = PersonProfileModel(target: .username("hidden_one"), service: FakeSocialService(people: [hidden]), languageCode: "en")
        await signedOut.load()
        #expect(signedOut.phase == .needsProfile)
    }

    @Test func blockClosesTheProfileAndReportIsRecorded() async {
        let fake = service()
        let model = PersonProfileModel(target: .id(bob.id), service: fake, languageCode: "en")
        await model.load()
        #expect(await model.report(reason: .spam, note: "x"))
        #expect(await fake.reports.count == 1)
        #expect(await model.block())
        await model.load()
        #expect(model.phase == .notFound)
    }
}

@MainActor
@Suite struct FollowListModelTests {
    private let bob = SocialPerson(id: UUID(), username: "bob", displayName: "Bob")
    private let carol = SocialPerson(id: UUID(), username: "carol", displayName: "Carol")

    @Test func listsAndRequestsReflectActions() async {
        let service = FakeSocialService(profile: SocialProfile(username: "me_lifts", displayName: "Me"), people: [bob, carol], followers: [bob.id],
            incoming: [carol.id])
        let model = FollowListModel(owner: nil, service: service)
        await model.load(.followers)
        await model.load(.requests)
        #expect(model.people[.followers]?.map(\.username) == ["bob"])
        #expect(model.people[.requests]?.map(\.username) == ["carol"])
        await model.respond(to: carol, accept: true)
        #expect(model.people[.requests]?.isEmpty == true)
        await model.load(.followers)
        #expect(model.people[.followers]?.count == 2)
        await model.removeFollower(bob)
        #expect(model.people[.followers]?.map(\.username) == ["carol"])
    }

    @Test func aFailingFirstLoadIsMarkedFailed() async {
        let service = FakeSocialService()
        await service.setFailure(.failed)
        let model = FollowListModel(owner: nil, service: service)
        await model.load(.followers)
        #expect(model.failed.contains(.followers))
    }
}

@MainActor
@Suite struct SocialRankingModelTests {
    private let bob = SocialPerson(id: UUID(), username: "bob", displayName: "Bob", isPrivate: false)
    private let me = SocialProfile(username: "me_lifts", displayName: "Me", sharesScore: true)

    private func service(profile: SocialProfile) -> FakeSocialService {
        FakeSocialService(profile: profile, people: [bob], following: [bob.id], views: [bob.id: SocialProfileView(person: bob,
            stats: SharedStats(weeklyWorkouts: 2, score: 72))])
    }

    @Test func ranksMeAmongPeopleIFollowAndMarksMyRow() async throws {
        let service = service(profile: me)
        try await service.publishScore(ScorePublication(score: 80, isProvisional: false, weeklyWorkouts: 4))
        let model = SocialRankingModel(service: service)
        await model.load()
        #expect(model.phase == .ready)
        #expect(model.current.map(\.username) == ["me_lifts", "bob"])
        #expect(model.current.first?.isMe == true)
        #expect(model.hasCompetition)
        await model.select(.weekly)
        #expect(model.current.map(\.username) == ["me_lifts", "bob"])
    }

    @Test func sharingOffLeavesMyValueEmptyAndOffersAHint() async {
        let model = SocialRankingModel(service: service(profile: SocialProfile(username: "me_lifts", displayName: "Me")))
        await model.load()
        #expect(model.myValueMissing)
        #expect(model.current.first?.username == "bob")
        #expect(!model.hasCompetition)
    }

    @Test func failureOnFirstLoadShowsFailed() async {
        let service = FakeSocialService(profile: me)
        await service.setFailure(.failed)
        let model = SocialRankingModel(service: service)
        await model.load()
        #expect(model.phase == .failed)
    }

    @Test func monthlyValuesCarryASignOnlyWhenPositive() {
        #expect(SocialRankingModel.valueText(3, period: .month) == "+3")
        #expect(SocialRankingModel.valueText(0, period: .month) == "0")
        #expect(SocialRankingModel.valueText(3, period: .score) == "3")
    }
}

@MainActor
@Suite struct AvatarSaveTests {
    private let me = SocialProfile(username: "me_lifts", displayName: "Me")

    @Test func aNewPhotoIsUploadedAndTheOldOneRemoved() async throws {
        let service = FakeSocialService(profile: SocialProfile(username: "me_lifts", displayName: "Me", avatar: .photo("me/old.jpg")))
        let model = SocialModel(service: service)
        await model.load()
        var draft = try #require(model.profile)
        draft.avatar = .mascot("pink_bunny")
        #expect(await model.save(draft, newPhoto: Data([1, 2, 3])))
        #expect(model.profile?.avatar.photoPath?.hasSuffix(".jpg") == true)
        #expect(model.profile?.avatar.photoPath != "me/old.jpg")
        #expect(await service.uploadedAvatars.count == 1)
        #expect(await service.deletedAvatars == ["me/old.jpg"])
    }

    @Test func turningSocialOffRemovesThePhoto() async {
        let service = FakeSocialService(profile: SocialProfile(username: "me_lifts", displayName: "Me", avatar: .photo("me/old.jpg")))
        let model = SocialModel(service: service)
        await model.load()
        await model.turnOff()
        #expect(model.phase == .off)
        #expect(await service.deletedAvatars == ["me/old.jpg"])
    }

    @Test func pickingAMascotInsteadDropsThePhoto() async throws {
        let service = FakeSocialService(profile: SocialProfile(username: "me_lifts", displayName: "Me", avatar: .photo("me/old.jpg")))
        let model = SocialModel(service: service)
        await model.load()
        var draft = try #require(model.profile)
        draft.avatar = .mascot("blue_towel")
        #expect(await model.save(draft))
        #expect(model.profile?.avatar == .mascot("blue_towel"))
        #expect(await service.deletedAvatars == ["me/old.jpg"])
        #expect(await service.uploadedAvatars.isEmpty)
    }
}
