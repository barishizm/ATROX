@testable import DataKit
import Foundation
import Testing

private func recipeDoc(kcal: Int = 300) -> JSONValue {
    var draft = RecipeDraft(id: "test-bowl")
    draft.en.name = "Test bowl"
    draft.en.summary = "A bowl."
    draft.en.steps = ["Mix."]
    draft.tr.name = "Test kasesi"
    draft.kcal = Double(kcal)
    draft.proteinG = 20
    draft.carbsG = 30
    draft.fatG = 8
    draft.servingGrams = 350
    draft.ingredients = [.init(id: "oats", grams: 100, nameEN: "Oats", nameTR: "Yulaf")]
    return draft.doc
}

private func row(_ id: String, kcal: Int = 300, photo: String? = nil, deleted: Bool = false, at: String = "2026-12-05T10:00:00+00:00") -> RecipeRow {
    RecipeRow(id: id, doc: recipeDoc(kcal: kcal), photoPath: photo, updatedAt: at, deletedAt: deleted ? at : nil)
}

private actor FakeRemote: ContentRemote {
    var recipes: [RecipeRow] = []
    var foods: [CuratedFood] = []
    var offline = false
    var requestedSince: [String?] = []
    func set(recipes: [RecipeRow], foods: [CuratedFood] = []) { self.recipes = recipes; self.foods = foods }
    func setOffline(_ value: Bool) { offline = value }
    func isAdmin() async throws -> Bool { true }
    func recipeChanges(since: String?) async throws -> [RecipeRow] {
        if offline { throw ContentRemoteError.transient("offline") }
        requestedSince.append(since)
        return recipes.filter { since == nil || $0.updatedAt > since! }
    }
    func foodChanges(since: String?) async throws -> [CuratedFood] {
        if offline { throw ContentRemoteError.transient("offline") }
        return foods
    }
    func food(barcode: String) async throws -> CuratedFood? {
        if offline { throw ContentRemoteError.transient("offline") }
        return foods.first { $0.barcode == barcode }
    }
    func saveRecipe(id: String, doc: JSONValue, photoPath: String?) async throws {}
    func deleteRecipe(id: String) async throws {}
    func saveFood(_ food: CuratedFood) async throws {}
    func deleteFood(id: UUID) async throws {}
    func uploadPhoto(_ data: Data, recipeId: String, contentType: String) async throws -> String { "x.jpg" }
}

@Suite("Admin content")
struct AdminContentTests {
    private func bundled() throws -> [Recipe] {
        let url = URL(fileURLWithPath: #filePath)
            .appending(path: "../../../../../App/Resources/recipes.v1.json").standardized
        return try RecipeCatalog.decode(Data(contentsOf: url))
    }

    @Test func draftDocumentDecodesAsRecipe() throws {
        let recipe = try #require(row("test-bowl", photo: "test-bowl-1.jpg").recipe)
        #expect(recipe.id == "test-bowl")
        #expect(recipe.photoPath == "test-bowl-1.jpg")
        #expect(recipe.perServing.kcal == 300)
        #expect(recipe.text(language: "tr").name == "Test kasesi")
        // Turkish falls back to English where left empty.
        #expect(recipe.text(language: "tr").steps == ["Mix."])
        #expect(recipe.ingredients.first?.name["tr"] == "Yulaf")
    }

    @Test func deletedRowHasNoRecipe() {
        #expect(row("x", deleted: true).recipe == nil)
    }

    @Test func draftValidation() {
        var draft = RecipeDraft(id: "Bad Id")
        #expect(draft.validationIssue == "id")
        draft.id = "good-id"
        #expect(draft.validationIssue == "name")
        draft.en.name = "Good"
        draft.en.steps = ["Do it"]
        #expect(draft.validationIssue == "ingredients")
        draft.ingredients = [.init(grams: 50, nameEN: "Oats")]
        draft.servingGrams = 200
        #expect(draft.validationIssue == nil)
        draft.kcal = 5000
        #expect(draft.validationIssue == "nutrition")
    }

    @Test func draftRoundTripsAnExistingRecipe() throws {
        let existing = try #require(try bundled().first)
        let draft = RecipeDraft(existing)
        let back = try #require(RecipeRow(id: existing.id, doc: draft.doc, photoPath: nil, updatedAt: "t", deletedAt: nil).recipe)
        #expect(back.perServing == existing.perServing)
        #expect(back.ingredients == existing.ingredients)  // units, details and notes survive an admin edit
        #expect(back.text(language: "en") == existing.text(language: "en"))
    }

    @Test func draftWritesUnitOnlyWithAPositiveAmount() throws {
        var draft = RecipeDraft(id: "x")
        draft.ingredients = [
            .init(grams: 100, nameEN: "Milk", amount: 100, unit: .milliliter, detailEN: "cold"),
            .init(grams: 50, nameEN: "Oats", amount: 0, unit: .piece),
        ]
        guard case let .object(doc) = draft.doc, case let .array(items) = doc["ingredients"],
              case let .object(milk) = items[0], case let .object(oats) = items[1] else { Issue.record("shape"); return }
        #expect(milk["unit"] == .string("ml"))
        #expect(milk["detail"] == .object(["en": .string("cold"), "tr": .string("cold")]))
        #expect(oats["unit"] == nil && oats["amount"] == nil)
    }

    @Test func mergeReplacesHidesAndAppends() throws {
        let catalog = try bundled()
        let first = catalog[0].id
        let second = catalog[1].id
        let merged = RecipeMerge.merge(bundled: catalog, remote: [
            row(first, kcal: 111), row(second, deleted: true), row("brand-new"),
        ])
        #expect(merged.count == catalog.count)  // one replaced, one hidden, one appended
        #expect(merged.first { $0.id == first }?.perServing.kcal == 111)
        #expect(!merged.contains { $0.id == second })
        #expect(merged.last?.id == "brand-new")
        #expect(RecipeMerge.merge(bundled: catalog, remote: []).map(\.id) == catalog.map(\.id))
    }

    @Test func storeFetchesOnlyChangesAndWorksOffline() async throws {
        let remote = FakeRemote()
        await remote.set(recipes: [row("a", at: "2026-12-05T10:00:00+00:00")])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("content-\(UUID().uuidString).json")
        let store = ContentStore(remote: remote, fileURL: file)
        #expect(await store.refresh())
        #expect(await store.recipeRows().count == 1)
        await remote.set(recipes: [row("a", at: "2026-12-05T10:00:00+00:00"), row("b", at: "2026-12-05T11:00:00+00:00")])
        #expect(await store.refresh())
        #expect(await remote.requestedSince == [nil, "2026-12-05T10:00:00+00:00"])
        #expect(await store.recipeRows().map(\.id).sorted() == ["a", "b"])
        // A new store (app restart) reads the cache even while offline.
        await remote.setOffline(true)
        let restarted = ContentStore(remote: remote, fileURL: file)
        #expect(await restarted.refresh() == false)
        #expect(await restarted.recipeRows().count == 2)
    }

    @Test func curatedBarcodeBeatsOpenFoodFacts() async throws {
        let remote = FakeRemote()
        await remote.set(recipes: [], foods: [CuratedFood(barcode: "8690000000017", name: "Fixed", kcalPer100g: 400, proteinPer100g: 10)])
        let store = ContentStore(remote: remote, fileURL: nil)
        let service = CuratedPackagedFoodService(base: StubFoods(), curated: { await store.packagedFood(barcode: $0) })
        #expect(try await service.product(barcode: "8690000000017")?.name == "Fixed")
        #expect(try await service.product(barcode: "8690000000024")?.name == "Open Food Facts item")
        await remote.setOffline(true)
        #expect(try await service.product(barcode: "8690000000017")?.name == "Fixed")  // cached
    }

    @Test func foodValidationMirrorsServer() {
        var food = CuratedFood(barcode: "8690000000017", name: "X", kcalPer100g: 100)
        #expect(food.validationIssue == nil)
        food.barcode = "12"
        #expect(food.validationIssue == "barcode")
        food.barcode = nil
        #expect(food.validationIssue == "key")
        food.commonId = "banana"
        food.proteinPer100g = 60
        food.carbsPer100g = 60
        #expect(food.validationIssue == "macros")
        food.proteinPer100g = 1
        food.kcalPer100g = 1000
        #expect(food.validationIssue == "kcal")
    }

    @Test func remoteBuildsAuthorisedRequestsAndMapsForbidden() async throws {
        final class Box: @unchecked Sendable { var requests: [URLRequest] = []; var status = 204 }
        let box = Box()
        let remote = SupabaseContentRemote(baseURL: URL(string: "https://x.test")!, anonKey: "anon", accessToken: { "tok" }) { request in
            box.requests.append(request)
            let body = box.status == 403 ? Data(#"{"message":"new row violates row-level security policy"}"#.utf8) : Data("[]".utf8)
            return (body, HTTPURLResponse(url: request.url!, statusCode: box.status, httpVersion: nil, headerFields: nil)!)
        }
        try await remote.saveRecipe(id: "a", doc: recipeDoc(), photoPath: nil)
        let request = try #require(box.requests.last)
        #expect(request.url?.absoluteString == "https://x.test/rest/v1/recipes?on_conflict=id")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer tok")
        #expect(request.value(forHTTPHeaderField: "Prefer")?.contains("merge-duplicates") == true)
        box.status = 403
        await #expect(throws: ContentRemoteError.forbidden) { try await remote.saveRecipe(id: "a", doc: recipeDoc(), photoPath: nil) }
        let signedOut = SupabaseContentRemote(baseURL: URL(string: "https://x.test")!, anonKey: "anon", accessToken: { nil }) { _ in
            (Data(), URLResponse())
        }
        await #expect(throws: ContentRemoteError.unauthorized) { _ = try await signedOut.isAdmin() }
    }
}

private struct StubFoods: PackagedFoodService {
    func product(barcode: String) async throws -> PackagedFood? {
        PackagedFood(barcode: barcode, name: "Open Food Facts item", caloriesPer100g: 1, proteinPer100g: 0, carbsPer100g: 0, fatPer100g: 0)
    }
    func search(_ query: String, languageCode: String) async throws -> [PackagedFood] { [] }
}
