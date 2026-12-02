import DataKit
import Foundation

/// Social wiring of the composition root (P086).
extension AppContainer {
    #if DEBUG
    /// `-uitest-fake-social`: an in-memory social backend with one discoverable person to find.
    static func uiTestSocial() -> (any SocialService)? {
        guard ProcessInfo.processInfo.arguments.contains("-uitest-fake-social") else { return nil }
        let args = ProcessInfo.processInfo.arguments
        let bob = SocialPerson(id: UUID(), username: "bob_lifts", displayName: "Bob", avatar: .mascot("orange_dj"), isPrivate: false)
        guard args.contains("-uitest-fake-social-joined") else { return FakeSocialService(people: [bob]) }
        // A signed-up user with a few people around, for screenshots and UI tests of the filled-in screens.
        let ayse = SocialPerson(
            id: UUID(), username: "ayse_k", displayName: "Ayşe Kaya", bio: "Bacak günü hiç atlanmaz.",
            avatar: .mascot("pink_bunny"), isPrivate: false, followsMe: true
        )
        let mert = SocialPerson(id: UUID(), username: "mert_t", displayName: "Mert Tan", avatar: .mascot("blue_towel"), isPrivate: true)
        let day = Date(timeIntervalSinceNow: -86_400)
        let ayseView = SocialProfileView(
            person: ayse, followersCount: 128, followingCount: 64, stats: SharedStats(weeklyWorkouts: 4, workoutsTotal: 212, score: 78),
            activityAccess: .visible, programsAccess: .visible, recordsAccess: .visible, bodyWeightAccess: .locked,
            activity: [
                SharedWorkout(id: UUID(), name: "Bacak", startedAt: day, durationSeconds: 4_200, exerciseCount: 6, setCount: 20, volumeKg: 9_450),
                SharedWorkout(
                    id: UUID(), name: "Üst vücut", startedAt: day.addingTimeInterval(-172_800), durationSeconds: 3_600,
                    exerciseCount: 5, setCount: 16, volumeKg: 6_120
                )
            ],
            programs: [SharedProgram(id: UUID(), name: "Üst / Alt", days: [
                SharedProgramDay(id: UUID(), name: "Üst", exercises: [
                    SharedProgramExercise(name: "Bench Press", sets: 4, repsMin: 6, repsMax: 10),
                    SharedProgramExercise(name: "Barbell Row", sets: 4, repsMin: 8, repsMax: 8)])])],
            records: [
                SharedRecord(exercise: "Squat", kind: .e1rm, valueKg: 142.5, date: day),
                SharedRecord(exercise: "Deadlift", kind: .weight, valueKg: 160, date: day.addingTimeInterval(-864_000))
            ]
        )
        let mertView = SocialProfileView(person: mert, followersCount: 41, followingCount: 30)
        let me = SocialProfile(
            username: "barish", displayName: "Barış", bio: "Güç antrenmanı, yavaş ilerleme.", avatar: .mascot("cream_lifter"),
            isPrivate: true, sharesScore: true, activity: .followers, programs: .followers
        )
        return FakeSocialService(
            profile: me, people: [bob, ayse, mert], following: [ayse.id], followers: [ayse.id, bob.id], incoming: [mert.id],
            views: [ayse.id: ayseView, mert.id: mertView]
        )
    }
    #else
    static func uiTestSocial() -> (any SocialService)? { nil }
    #endif
}
