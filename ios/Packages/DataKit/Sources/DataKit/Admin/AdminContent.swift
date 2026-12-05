import Foundation

/// One `recipes` row as the server stores it: the recipe document plus bookkeeping.
public struct RecipeRow: Sendable, Equatable, Codable {
    public let id: String
    public let doc: JSONValue
    public let photoPath: String?
    public let updatedAt: String
    public let deletedAt: String?

    public init(id: String, doc: JSONValue, photoPath: String?, updatedAt: String, deletedAt: String?) {
        self.id = id
        self.doc = doc
        self.photoPath = photoPath
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, doc
        case photoPath = "photo_path"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    public var isDeleted: Bool { deletedAt != nil }

    /// The recipe the document describes; nil for a deleted row or an unreadable document.
    public var recipe: Recipe? {
        guard !isDeleted, case .object(var fields) = doc else { return nil }
        fields["id"] = .string(id)
        fields["photo_path"] = photoPath.map { .string($0) } ?? .null
        guard let data = try? JSONEncoder().encode(JSONValue.object(fields)) else { return nil }
        return try? RecipeCatalog.decodeOne(data)
    }
}

/// An admin-corrected food: nutrition per 100 g for a barcode and/or one of the app's common foods.
public struct CuratedFood: Sendable, Equatable, Codable, Identifiable {
    public let id: UUID
    public var barcode: String?
    public var commonId: String?
    public var name: String
    public var kcalPer100g: Double
    public var proteinPer100g: Double
    public var carbsPer100g: Double
    public var fatPer100g: Double
    public var servingGrams: Double?
    public var updatedAt: String?
    public var deletedAt: String?

    public init(
        id: UUID = UUID(), barcode: String? = nil, commonId: String? = nil, name: String, kcalPer100g: Double,
        proteinPer100g: Double = 0, carbsPer100g: Double = 0, fatPer100g: Double = 0, servingGrams: Double? = nil,
        updatedAt: String? = nil, deletedAt: String? = nil
    ) {
        self.id = id
        self.barcode = barcode
        self.commonId = commonId
        self.name = name
        self.kcalPer100g = kcalPer100g
        self.proteinPer100g = proteinPer100g
        self.carbsPer100g = carbsPer100g
        self.fatPer100g = fatPer100g
        self.servingGrams = servingGrams
        self.updatedAt = updatedAt
        self.deletedAt = deletedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, barcode, name
        case commonId = "common_id"
        case kcalPer100g = "kcal_100g"
        case proteinPer100g = "protein_100g"
        case carbsPer100g = "carbs_100g"
        case fatPer100g = "fat_100g"
        case servingGrams = "serving_grams"
        case updatedAt = "updated_at"
        case deletedAt = "deleted_at"
    }

    public var isDeleted: Bool { deletedAt != nil }

    /// The packaged-food view of a barcode correction; nil without a barcode.
    public var packaged: PackagedFood? {
        guard let barcode, !isDeleted else { return nil }
        return PackagedFood(
            barcode: barcode, name: name, caloriesPer100g: kcalPer100g, proteinPer100g: proteinPer100g,
            carbsPer100g: carbsPer100g, fatPer100g: fatPer100g, servingGrams: servingGrams
        )
    }

    /// Why the values cannot be saved (mirrors the server's CHECK constraints); nil when they are fine.
    public var validationIssue: String? {
        if barcode == nil && commonId == nil { return "key" }
        if let barcode, !OpenFoodFacts.isValidBarcode(barcode) { return "barcode" }
        if name.trimmingCharacters(in: .whitespaces).isEmpty || name.count > 120 { return "name" }
        if !(0...900).contains(kcalPer100g) { return "kcal" }
        for value in [proteinPer100g, carbsPer100g, fatPer100g] where !(0...100).contains(value) { return "macros" }
        if proteinPer100g + carbsPer100g + fatPer100g > 100.5 { return "macros" }
        if let servingGrams, !(1...5000).contains(servingGrams) { return "serving" }
        return nil
    }
}

public enum RecipeMerge {
    /// The bundled catalog with the server's changes laid over it by id: a live row replaces the bundled recipe, a
    /// deleted row hides it, and rows of new ids are appended in the order given.
    public static func merge(bundled: [Recipe], remote: [RecipeRow]) -> [Recipe] {
        let byId = Dictionary(remote.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
        var result = bundled.compactMap { recipe -> Recipe? in
            guard let row = byId[recipe.id] else { return recipe }
            return row.recipe
        }
        let known = Set(bundled.map(\.id))
        for row in remote where !known.contains(row.id) {
            if let recipe = row.recipe, !result.contains(where: { $0.id == recipe.id }) { result.append(recipe) }
        }
        return result
    }
}

/// Looks a barcode up in the admin-curated foods first and falls back to another service (Open Food Facts).
public struct CuratedPackagedFoodService: PackagedFoodService {
    private let base: any PackagedFoodService
    private let curated: @Sendable (String) async -> PackagedFood?

    public init(base: any PackagedFoodService, curated: @escaping @Sendable (String) async -> PackagedFood?) {
        self.base = base
        self.curated = curated
    }

    public func product(barcode: String) async throws -> PackagedFood? {
        if let food = await curated(barcode) { return food }
        return try await base.product(barcode: barcode)
    }

    public func search(_ query: String, languageCode: String) async throws -> [PackagedFood] {
        try await base.search(query, languageCode: languageCode)
    }
}
