import DataKit
import Foundation
import Observation
import UIKit

/// Saves what an admin edits. The server decides whether the account may write (RLS); a refusal shows as `.forbidden`.
@MainActor
@Observable
final class AdminSaveModel {
    enum Failure: Equatable { case invalid(String), forbidden, offline, rejected(String) }

    private(set) var isSaving = false
    private(set) var failure: Failure?

    private let remote: any ContentRemote
    private let store: ContentStore?

    init(remote: any ContentRemote, store: ContentStore?) {
        self.remote = remote
        self.store = store
    }

    func saveRecipe(_ draft: RecipeDraft, photo: Data?, currentPhotoPath: String?) async -> Bool {
        if let issue = draft.validationIssue { failure = .invalid(issue); return false }
        return await run {
            var path = currentPhotoPath
            if let photo { path = try await self.remote.uploadPhoto(photo, recipeId: draft.id, contentType: "image/jpeg") }
            try await self.remote.saveRecipe(id: draft.id, doc: draft.doc, photoPath: path)
        }
    }

    func deleteRecipe(_ draft: RecipeDraft) async -> Bool {
        await run {
            // A bundled recipe has no server row yet; saving first gives the tombstone a row to mark.
            try await self.remote.saveRecipe(id: draft.id, doc: draft.doc, photoPath: nil)
            try await self.remote.deleteRecipe(id: draft.id)
        }
    }

    func saveFood(_ food: CuratedFood) async -> Bool {
        if let issue = food.validationIssue { failure = .invalid(issue); return false }
        return await run {
            var food = food
            // One row per barcode: editing a barcode that already has a correction updates that row.
            if let barcode = food.barcode, let existing = try await self.remote.food(barcode: barcode) {
                food = CuratedFood(
                    id: existing.id, barcode: food.barcode, commonId: food.commonId ?? existing.commonId, name: food.name,
                    kcalPer100g: food.kcalPer100g, proteinPer100g: food.proteinPer100g, carbsPer100g: food.carbsPer100g,
                    fatPer100g: food.fatPer100g, servingGrams: food.servingGrams
                )
            }
            try await self.remote.saveFood(food)
        }
    }

    func deleteFood(id: UUID) async -> Bool {
        await run { try await self.remote.deleteFood(id: id) }
    }

    private func run(_ work: @escaping () async throws -> Void) async -> Bool {
        isSaving = true
        failure = nil
        defer { isSaving = false }
        do {
            try await work()
            await store?.refresh()
            return true
        } catch ContentRemoteError.forbidden, ContentRemoteError.unauthorized {
            failure = .forbidden
        } catch ContentRemoteError.transient {
            failure = .offline
        } catch ContentRemoteError.rejected(let message) {
            failure = .rejected(message)
        } catch {
            failure = .rejected(error.localizedDescription)
        }
        return false
    }

    /// A JPEG of at most `maxBytes` (the bucket's 400 KB limit), scaled to `maxEdge` px on its longest side.
    nonisolated static func jpeg(from data: Data, maxEdge: CGFloat = 1200, maxBytes: Int = 380_000) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let scale = min(1, maxEdge / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        var quality: CGFloat = 0.85
        while quality > 0.2 {
            if let out = resized.jpegData(compressionQuality: quality), out.count <= maxBytes { return out }
            quality -= 0.1
        }
        return nil
    }
}
