#if DEBUG
import CoachKit
import DataKit
import Foundation
import SwiftData

/// `-debug-showcase`: the demo account as the App Store pictures need it (`tools/store/shoot.sh`): a day of meals and water, a
/// target, and a conversation with the coach. All of it is made up; nothing leaves the device and nothing is compiled into
/// a release.
enum DebugShowcase {
    static let isOn = ProcessInfo.processInfo.arguments.contains("-debug-showcase")
    private static var isTurkish: Bool { Locale.preferredLanguages.first?.hasPrefix("tr") ?? false }

    private struct Meal {
        var type: MealType, name: String, calories: Double, protein: Double, carbs: Double, fat: Double
    }

    private struct Lift {
        var id: String, name: String, sets: Double, from: Double, to: Double
    }

    static func seed(_ store: ModelContainer, userId: UUID) async throws {
        try await ConsentService(repository: SwiftDataConsentRepository(modelContainer: store)).setAISharing(true, userId: userId)
        let food = SwiftDataNutritionRepository(modelContainer: store)
        if let profile = await AppContainer.nutritionProfile(userId: userId, in: store), let input = profile.input(everyday: .sedentary) {
            let plan = WeightPlan(direction: .lose, goalWeightKg: EnergyPlanner.suggestedGoalWeight(for: input, direction: .lose))
            let values = EnergyPlanner.plan(for: input, wanting: plan).values
            _ = try await food.setTarget(NutritionTargetInput(mode: .auto, values: values, activity: .sedentary), userId: userId)
            let basis = TargetRecord.Basis(input: input, values: values, goal: profile.goal)
            let record = TargetRecord(plan: plan, startWeightKg: input.weightKg, startedAt: .now, basis: basis)
            _ = try await SwiftDataDiaryRepository(modelContainer: store).add(record.log, userId: userId)
        }
        let morning = Calendar.current.startOfDay(for: .now)
        let turkish = isTurkish
        let meals = [
            Meal(type: .breakfast, name: turkish ? "Yumurta, peynir, tam buğday ekmeği" : "Eggs, cheese, whole-grain bread",
                 calories: 465, protein: 29, carbs: 38, fat: 21),
            Meal(type: .lunch, name: turkish ? "Tavuk, pirinç, salata" : "Chicken, rice, salad", calories: 712, protein: 58, carbs: 78, fat: 17),
            Meal(type: .snack, name: turkish ? "Yoğurt, yaban mersini" : "Yogurt, blueberries", calories: 98, protein: 11, carbs: 12, fat: 1),
        ]
        for (index, meal) in meals.enumerated() {
            _ = try await food.add(FoodEntryInput(
                eatenAt: morning.addingTimeInterval(Double(index) * 60), meal: meal.type, name: meal.name, calories: meal.calories, proteinG: meal.protein,
                carbsG: meal.carbs, fatG: meal.fat, source: .manual
            ), userId: userId)
        }
        // Earlier days, for the streak.
        for day in 1...8 {
            _ = try await food.add(FoodEntryInput(
                eatenAt: morning.addingTimeInterval(-86_400 * Double(day) + 43_200), meal: .lunch, name: meals[1].name, calories: 1_980, proteinG: 118,
                source: .manual
            ), userId: userId)
        }
        for name in turkish ? ["Izgara somon", "Fırın patates", "Yoğurt"] : ["Grilled salmon", "Baked potatoes", "Yogurt"] {
            _ = try await food.add(FoodEntryInput(
                eatenAt: morning.addingTimeInterval(-86_400 + 68_400), meal: .dinner, name: name, calories: 190, proteinG: 14, carbsG: 12, fatG: 8,
                source: .manual
            ), userId: userId)
        }
        let diary = SwiftDataDiaryRepository(modelContainer: store)
        for glass in 0..<5 {
            _ = try await diary.add(DiaryLogInput(kind: .water, at: morning.addingTimeInterval(Double(glass) * 60), amount: 300), userId: userId)
        }
    }

    static var question: String {
        isTurkish ? "Bench Press'im 72,5 kg'da takıldı. Ne yapayım?" : "My bench press is stuck at 72.5 kg. What should I do?"
    }

    /// Two answers' worth of text and a change to accept, in the form the real coach sends them.
    static func answer(threadId: UUID?) -> [CoachEvent] {
        let turkish = isTurkish
        let text = turkish
            ? """
            Son iki antrenmanda **72,5 kg × 6** yaptın, yani tekrar henüz ağırlığa yetişmedi. Bu normal.

            - Önce **3 × 8**'e çık, sonra 75 kg'a geç
            - Haftaya hafif bir bench günü ekle
            """
            : """
            You did **72.5 kg × 6** in your last two workouts: the weight went up and the reps have not caught up yet.\
             That is normal.

            - Reach **3 × 8** first, then go to 75 kg
            - Add a second, lighter bench day
            """
        let names = turkish ? ["Üst A · ağır", "Üst B · hafif"] : ["Upper A · heavy", "Upper B · light"]
        let days = [
            [
                Lift(id: "barbell-bench-press-medium-grip", name: "Barbell Bench Press", sets: 4, from: 5, to: 6),
                Lift(id: "bent-over-barbell-row", name: "Bent-Over Barbell Row", sets: 3, from: 6, to: 8),
            ],
            [
                Lift(id: "dumbbell-bench-press", name: "Dumbbell Bench Press", sets: 3, from: 8, to: 10),
                Lift(id: "pullups", name: "Pull-Up", sets: 3, from: 6, to: 10),
            ],
        ]
        let proposal = CoachProposal(id: "showcase", kind: .routine, data: .object([
            "name": .string(turkish ? "Bench odaklı" : "Bench focus"),
            "days": .array(zip(names, days).map { name, lifts in
                .object(["name": .string(name), "exercises": .array(lifts.map { lift in
                    .object([
                        "exercise_id": .string(lift.id), "name": .string(lift.name), "sets": .number(lift.sets),
                        "reps_min": .number(lift.from), "reps_max": .number(lift.to),
                    ])
                })])
            }),
        ]))
        return [
            .quota(CoachQuota(remaining: 4, dailyMessages: 5, resetAt: Date().addingTimeInterval(3_600), tier: .free)),
            .textDelta(text), .proposal(proposal), .done(threadId: threadId ?? UUID()),
        ]
    }
}
#endif
