import DataKit
import Foundation
import SwiftData
import WidgetKit

/// The Calories widget: the app keeps its numbers current and writes the water added there to the diary.
extension AppContainer {
    static let foodWidgetKind = "ATROXFoodWidget"

    /// Every local save may have been food or water. Waits a moment: a meal is saved food by food.
    func foodMayHaveChanged() {
        foodWidgetTask?.cancel()
        foodWidgetTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await self?.refreshFoodWidget()
        }
    }

    func refreshFoodWidget() async {
        guard let store = WidgetFoodStore.appGroup(), let userId = await currentUser()?.id, let food = await widgetFood(userId: userId) else { return }
        // Signed out while this was being worked out: the widgets were just emptied.
        guard await currentUser()?.id == userId, !Task.isCancelled else { return }
        if store.write(food) { WidgetCenter.shared.reloadTimelines(ofKind: Self.foodWidgetKind) }
    }

    func widgetFood(userId: UUID, now: Date = Date(), calendar: Calendar = .current) async -> WidgetFood? {
        guard let modelContainer else { return nil }
        let start = calendar.startOfDay(for: now)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return nil }
        let foods = SwiftDataNutritionRepository(modelContainer: modelContainer)
        guard let entries = try? await foods.entries(userId: userId, from: start, to: end) else { return nil }
        let day = NutritionDay.summarize(entries, on: now, calendar: calendar)
        let target = (try? await foods.target(userId: userId))?.values
        let water = (try? await SwiftDataDiaryRepository(modelContainer: modelContainer, clock: { now })
            .logs(userId: userId, kinds: [.water], from: start, to: end)) ?? []
        let profile = await Self.nutritionProfile(userId: userId, in: modelContainer, now: now)
        let unit = WaterUnit(weightUnit: profile?.weightUnit)
        return WidgetFood(
            userId: userId, day: start, eatenKcal: Int(day.calories.rounded()), targetKcal: target?.calories,
            proteinG: Int(day.proteinG.rounded()), proteinTargetG: target?.proteinG,
            waterMl: water.reduce(0) { $0 + $1.input.amount },
            waterGoalMl: await Self.waterGoalMl(userId: userId, profile: profile, in: modelContainer, now: now),
            cupMl: unit.cupsMl[0], usesOunces: unit == .fluidOunces
        )
    }

    /// Today's water goal as the diary counts it.
    static func waterGoalMl(userId: UUID, profile: NutritionProfile?, in modelContainer: ModelContainer, now: Date) async -> Double {
        let store = WaterGoalStore(userId: userId)
        let everyday = try? await SwiftDataNutritionRepository(modelContainer: modelContainer).target(userId: userId)?.activity
        return store.goalMl(plan: store.plan(for: profile, everyday: everyday, now: now), sex: profile?.sex)
    }

    /// Writes the water added on the widget to the diary, with the time it was drunk. A row that is there already stays one row.
    func saveWidgetWater(inbox: WaterInbox? = .appGroup()) async {
        guard let modelContainer, let inbox else { return }
        let taps = inbox.waiting()
        guard !taps.isEmpty, let userId = await currentUser()?.id else { return }
        let diary = SwiftDataDiaryRepository(modelContainer: modelContainer, clock: { Date() })
        var saved = 0
        for tap in taps {
            guard tap.userId == userId else { inbox.remove(tap); continue }
            do {
                let isNew = try await diary.add(DiaryLogInput(kind: .water, at: tap.at, amount: tap.ml), id: tap.id, userId: userId) != nil
                inbox.remove(tap)
                if isNew {
                    saved += 1
                    // Not the first time Health is asked: that belongs to a button in the app.
                    if HealthConnection().isConnected(userId: userId) { _ = await health.saveWater(id: tap.id, milliliters: tap.ml, date: tap.at) }
                }
            } catch DataError.invalidValue {
                inbox.remove(tap)
            } catch {
                // Kept for the next time.
                Log.app.error("Water from the widget was not saved: \(error)")
            }
        }
        guard saved > 0 else { return }
        foodRevision += 1
        await refreshFoodWidget()
        // Also when the numbers were written before the presses left the inbox: the widget would go on counting them twice.
        WidgetCenter.shared.reloadTimelines(ofKind: Self.foodWidgetKind)
    }
}
