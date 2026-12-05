import DataKit
import DesignSystem
import SwiftUI
import UIKit

/// A recipe's photo (`recipe-<id>.jpg` in the app bundle), or a branded placeholder until one is added.
struct RecipePhoto: View {
    @Environment(AppContainer.self) private var container
    let recipe: Recipe
    var name: String
    var cornerRadius: CGFloat = Radius.md

    var body: some View {
        Color.clear
            .overlay {
                if let url = remoteURL {
                    AsyncImage(url: url) { phase in
                        if let image = phase.image { image.resizable().scaledToFill() } else { local }
                    }
                } else {
                    local
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .accessibilityHidden(true)
    }

    /// An admin-uploaded photo (public bucket), when the recipe has one.
    private var remoteURL: URL? {
        guard let path = recipe.photoPath else { return nil }
        return container.recipePhotoBaseURL?.appendingPathComponent(path)
    }

    @ViewBuilder
    private var local: some View {
        if let image = Self.image(for: recipe.id) {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [DSColor.surfaceRaised, DSColor.accent.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Text(verbatim: String(name.prefix(1)))
                .font(.system(size: 72, weight: .heavy, design: .rounded))
                .foregroundStyle(.white.opacity(0.14))
            VStack {
                HStack {
                    Spacer()
                    Text(verbatim: recipe.cuisineFlag).font(.title2).padding(Spacing.sm)
                }
                Spacer()
            }
        }
    }

    private static let cache = NSCache<NSString, UIImage>()

    static func image(for id: String) -> UIImage? {
        let key = id as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let url = Bundle.main.url(forResource: "recipe-\(id)", withExtension: "jpg"),
              let image = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}
