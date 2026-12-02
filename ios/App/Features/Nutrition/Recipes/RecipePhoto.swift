import DataKit
import DesignSystem
import SwiftUI
import UIKit

/// A recipe's photo (`recipe-<id>.jpg` in the app bundle), or a branded placeholder until one is added.
struct RecipePhoto: View {
    let recipe: Recipe
    var name: String
    var cornerRadius: CGFloat = Radius.md

    var body: some View {
        Color.clear
            .overlay {
                if let image = Self.image(for: recipe.id) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    placeholder
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .accessibilityHidden(true)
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
