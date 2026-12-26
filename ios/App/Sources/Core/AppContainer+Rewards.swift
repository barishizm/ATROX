import DataKit
import Foundation

/// Rewards wiring of the composition root: where the XP history is read from.
extension AppContainer {
    /// UI tests keep the numbers but skip the pop-ups; `-uitest-celebrations` turns them back on for looking at them.
    static func makeRewardCenter() -> RewardCenter {
        let args = ProcessInfo.processInfo.arguments
        return RewardCenter(celebrationsEnabled: !args.contains { $0.hasPrefix("-uitest") } || args.contains("-uitest-celebrations"))
    }

    /// Points the reward center at the signed-in user's history. Safe to call again; it then only refreshes.
    func prepareRewards() async {
        guard let modelContainer, let user = await currentUser() else { return }
        let userId = user.id
        let workouts = SwiftDataWorkoutRepository(modelContainer: modelContainer)
        let foods = SwiftDataNutritionRepository(modelContainer: modelContainer)
        let diary = SwiftDataDiaryRepository(modelContainer: modelContainer, clock: { Date() })
        let measurements = SwiftDataMeasurementRepository(modelContainer: modelContainer)
        await rewards.configure(userId: userId) {
            let now = Date()
            let past = Date.distantPast
            let future = now.addingTimeInterval(2 * 86_400)
            let weighIns = (try? await measurements.all(userId: userId)) ?? []
            let profile = await Self.nutritionProfile(userId: userId, in: modelContainer, now: now)
            let store = WaterGoalStore(userId: userId)
            let everyday = try? await foods.target(userId: userId)?.activity
            let goal = store.goalMl(plan: store.plan(for: profile, everyday: everyday, now: now), sex: profile?.sex)
            let history = ActivityHistory(
                workouts: (try? await workouts.finishedDates(userId: userId)) ?? [],
                foods: (try? await foods.eatenDates(userId: userId, from: past, to: future)) ?? [],
                water: ((try? await diary.logs(userId: userId, kinds: [.water], from: past, to: future)) ?? [])
                    .map { ActivityHistory.WaterSip(at: $0.input.at, ml: $0.input.amount) },
                weighIns: weighIns.map(\.input.date), waterGoals: store.rewardGoals(todayMl: goal, now: now)
            )
            // Days from before the goal was personal keep the old one.
            return (history, WaterNeed.drinksMl(sex: profile?.sex))
        }
    }

    /// The user logged something: count it and celebrate.
    func rewardsDidLog() {
        Task { await rewards.didLog() }
    }
}
