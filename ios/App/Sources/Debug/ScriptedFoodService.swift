#if DEBUG
import CoachKit
import DataKit
import Foundation

/// `-uitest-fake-coach`: a scripted food analysis (no network), so the capture, editor and save flow can be exercised
/// in the Simulator and in UI tests.
struct ScriptedFoodService: FoodAnalyzeService {
    func analyze(_ input: FoodAnalyzeInput, locale: String) async throws -> FoodAnalysis {
        // Long enough to change one's mind while it runs.
        let isSlow = ProcessInfo.processInfo.arguments.contains("-uitest-slow-food")
        try await Task.sleep(for: .milliseconds(isSlow ? 6000 : 700))
        let turkish = locale.hasPrefix("tr")
        return FoodAnalysis(
            mealName: turkish ? "Tavuk ve pilav" : "Chicken and rice",
            items: [
                FoodAnalysisItem(
                    name: turkish ? "Izgara tavuk göğsü" : "Grilled chicken breast",
                    grams: 150,
                    calories: 248,
                    proteinG: 46,
                    carbsG: 0,
                    fatG: 5.4,
                    confidence: 0.8
                ),
                FoodAnalysisItem(name: turkish ? "Pirinç pilavı" : "Rice", grams: 200, calories: 260, proteinG: 5, carbsG: 56, fatG: 0.5, confidence: 0.7),
                FoodAnalysisItem(name: turkish ? "Çoban salata" : "Side salad", grams: 120, calories: 45, proteinG: 1.5, carbsG: 7, fatG: 1.5, confidence: 0.4),
            ],
            notes: turkish ? "Sos miktarı tahmindir." : "Sauce amount is a guess.", remaining: 2, limit: 3
        )
    }
}

/// With `-uitest-fake-camera`: one known product, everything else is not in the database.
struct ScriptedPackagedFoods: PackagedFoodService {
    private let granola = PackagedFood(
        barcode: ScriptedCamera.code, name: "Granola", caloriesPer100g: 450, proteinPer100g: 10, carbsPer100g: 62, fatPer100g: 17, servingGrams: 45
    )

    func product(barcode: String) async throws -> PackagedFood? {
        try await Task.sleep(for: .milliseconds(400))
        return barcode == granola.barcode ? granola : nil
    }

    func search(_ query: String, languageCode: String) async throws -> [PackagedFood] {
        granola.name.lowercased().hasPrefix(query.lowercased()) ? [granola] : []
    }
}
#endif
