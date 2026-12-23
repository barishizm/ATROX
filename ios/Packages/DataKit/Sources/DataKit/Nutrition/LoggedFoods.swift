import Foundation

/// The foods someone has logged before, ready to be logged again.
public enum LoggedFoods {
    /// How far back a food still counts as something the person eats.
    public static let window: TimeInterval = 60 * 86_400

    /// One entry per food, the most recent version of it. Foods eaten in `meal` come first, then the most often logged
    /// ones, then the latest.
    public static func again(from entries: [FoodEntryInput], for meal: MealType) -> [FoodEntryInput] {
        struct Food {
            var latest: FoodEntryInput
            var inMeal = 0
            var total = 0
        }
        var foods: [String: Food] = [:]
        for entry in entries {
            let key = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
                .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            guard !key.isEmpty else { continue }
            var food = foods[key] ?? Food(latest: entry)
            if entry.eatenAt > food.latest.eatenAt { food.latest = entry }
            food.total += 1
            if entry.meal == meal { food.inMeal += 1 }
            foods[key] = food
        }
        return foods.values.sorted {
            if ($0.inMeal > 0) != ($1.inMeal > 0) { return $0.inMeal > 0 }
            if $0.inMeal != $1.inMeal { return $0.inMeal > $1.inMeal }
            if $0.total != $1.total { return $0.total > $1.total }
            return $0.latest.eatenAt > $1.latest.eatenAt
        }.map(\.latest)
    }
}

extension FoodEntryInput {
    /// Another amount of the same food; 1 is what was logged.
    public func scaled(by factor: Double) -> FoodEntryInput {
        guard factor > 0, factor != 1 else { return self }
        var copy = self
        copy.calories *= factor
        copy.proteinG *= factor
        copy.carbsG *= factor
        copy.fatG *= factor
        copy.grams = grams.map { $0 * factor }
        copy.items = items.map { item in
            var item = item
            item.grams *= factor
            item.calories *= factor
            item.proteinG *= factor
            item.carbsG *= factor
            item.fatG *= factor
            return item
        }
        return copy
    }

    /// The same food eaten now: new item ids, everything else as it was logged.
    public func again(meal: MealType, eatenAt: Date) -> FoodEntryInput {
        var copy = self
        copy.meal = meal
        copy.eatenAt = eatenAt
        copy.items = items.map { item in
            FoodItemDetail(
                name: item.name, grams: item.grams, calories: item.calories, proteinG: item.proteinG, carbsG: item.carbsG, fatG: item.fatG
            )
        }
        return copy
    }
}
