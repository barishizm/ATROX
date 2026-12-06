import Foundation

/// What the admin editor fills in for one recipe; `doc` is the JSON the server stores (same shape as `recipes.v1.json`).
public struct RecipeDraft: Sendable, Equatable {
    public struct Ingredient: Sendable, Equatable, Identifiable {
        public var id: String
        public var grams: Double
        public var nameEN: String
        public var nameTR: String
        /// The cooking amount in `unit`; 0 or no unit shows grams.
        public var amount: Double
        public var unit: RecipeUnit?
        public var detailEN: String
        public var detailTR: String
        /// The household measure ("2 tbsp"), kept as it was: the editor does not show it.
        public var note: [String: String]?

        public init(
            id: String = UUID().uuidString.lowercased(), grams: Double = 0, nameEN: String = "", nameTR: String = "",
            amount: Double = 0, unit: RecipeUnit? = nil, detailEN: String = "", detailTR: String = "", note: [String: String]? = nil
        ) {
            self.id = id
            self.grams = grams
            self.nameEN = nameEN
            self.nameTR = nameTR
            self.amount = amount
            self.unit = unit
            self.detailEN = detailEN
            self.detailTR = detailTR
            self.note = note
        }

        /// The stored JSON of this ingredient.
        var doc: JSONValue {
            var fields: [String: JSONValue] = [
                "id": .string(id), "grams": .number(grams),
                "name": .object(["en": .string(nameEN), "tr": .string(nameTR.isEmpty ? nameEN : nameTR)]),
            ]
            if let unit, amount > 0 {
                fields["amount"] = .number(amount)
                fields["unit"] = .string(unit.rawValue)
            }
            let detail = detailEN.trimmingCharacters(in: .whitespaces)
            if !detail.isEmpty {
                fields["detail"] = .object(["en": .string(detail), "tr": .string(detailTR.isEmpty ? detail : detailTR)])
            }
            if let note { fields["note"] = .object(note.mapValues { .string($0) }) }
            return .object(fields)
        }
    }

    public struct Text: Sendable, Equatable {
        public var name = ""
        public var summary = ""
        public var steps: [String] = [""]
        public var tip = ""
        public init() {}
    }

    public var id: String
    public var cuisine = "INT"
    public var course: RecipeCourse = .main
    public var difficulty: RecipeDifficulty = .easy
    public var activeMinutes = 20
    public var wait: RecipeWait?
    public var servings = 2
    public var diet: DietStyle = .anything
    public var kcal = 0.0
    public var proteinG = 0.0
    public var carbsG = 0.0
    public var fatG = 0.0
    public var servingGrams = 0.0
    public var ingredients: [Ingredient] = [Ingredient()]
    public var en = Text()
    public var tr = Text()

    public init(id: String = "") { self.id = id }

    /// A draft that edits `recipe`.
    public init(_ recipe: Recipe) {
        id = recipe.id
        cuisine = recipe.cuisine
        course = recipe.course
        difficulty = recipe.difficulty
        activeMinutes = recipe.activeMinutes
        wait = recipe.wait
        servings = recipe.servings
        diet = recipe.diet
        kcal = Double(recipe.perServing.kcal)
        proteinG = recipe.perServing.proteinG
        carbsG = recipe.perServing.carbsG
        fatG = recipe.perServing.fatG
        servingGrams = Double(recipe.perServing.grams)
        ingredients = recipe.ingredients.map {
            Ingredient(
                id: $0.id, grams: $0.grams, nameEN: $0.name["en"] ?? "", nameTR: $0.name["tr"] ?? "",
                amount: $0.amount ?? 0, unit: $0.unit, detailEN: $0.detail?["en"] ?? "", detailTR: $0.detail?["tr"] ?? "",
                note: $0.note
            )
        }
        func text(_ code: String) -> Text {
            var value = Text()
            if let source = recipe.translations[code] {
                value.name = source.name
                value.summary = source.summary
                value.steps = source.steps
                value.tip = source.tip ?? ""
            }
            return value
        }
        en = text("en")
        tr = text("tr")
    }

    /// The first problem that blocks saving, as a short key; nil when the draft is complete.
    public var validationIssue: String? {
        if id.range(of: "^[a-z0-9][a-z0-9_-]{1,59}$", options: .regularExpression) == nil { return "id" }
        if en.name.trimmingCharacters(in: .whitespaces).isEmpty { return "name" }
        if en.steps.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) { return "steps" }
        let named = ingredients.filter { !$0.nameEN.trimmingCharacters(in: .whitespaces).isEmpty && $0.grams > 0 }
        if named.isEmpty { return "ingredients" }
        if !(1...600).contains(activeMinutes) || !(1...24).contains(servings) { return "time" }
        if !(0...3000).contains(kcal) || !(0...300).contains(proteinG) || !(0...500).contains(carbsG) || !(0...300).contains(fatG) {
            return "nutrition"
        }
        if !(1...3000).contains(servingGrams) { return "grams" }
        return nil
    }

    private func textValue(_ text: Text, fallback: Text) -> JSONValue {
        let name = text.name.isEmpty ? fallback.name : text.name
        let summary = text.summary.isEmpty ? fallback.summary : text.summary
        let steps = text.steps.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        var fields: [String: JSONValue] = [
            "name": .string(name), "summary": .string(summary),
            "steps": .array((steps.isEmpty ? fallback.steps.filter { !$0.isEmpty } : steps).map { .string($0) }),
        ]
        let tip = text.tip.isEmpty ? fallback.tip : text.tip
        if !tip.isEmpty { fields["tip"] = .string(tip) }
        return .object(fields)
    }

    /// The document the server stores. Turkish text falls back to English where left empty.
    public var doc: JSONValue {
        let listed = ingredients.filter { !$0.nameEN.trimmingCharacters(in: .whitespaces).isEmpty && $0.grams > 0 }
        var fields: [String: JSONValue] = [
            "cuisine": .string(cuisine), "course": .string(course.rawValue), "difficulty": .string(difficulty.rawValue),
            "active_minutes": .int(activeMinutes), "servings": .int(servings), "diet": .string(diet.rawValue),
            "per_serving": .object([
                "kcal": .int(Int(kcal.rounded())), "protein_g": .number(proteinG), "carbs_g": .number(carbsG),
                "fat_g": .number(fatG), "grams": .int(Int(servingGrams.rounded())),
            ]),
            "ingredients": .array(listed.map(\.doc)),
            "translations": .object(["en": textValue(en, fallback: Text()), "tr": textValue(tr, fallback: en)]),
        ]
        if let wait { fields["wait"] = .string(wait.rawValue) }
        return .object(fields)
    }
}
