import SwiftUI
import UIKit

/// Renders a card to an image with `ImageRenderer` (P084). 1× scale of a 1080-wide layout = 1080 px wide.
@MainActor
enum ShareCardRenderer {
    static func image(content: ShareCardContent, options: ShareCardOptions, locale: Locale) -> UIImage? {
        let view = ShareCardView(content: content, options: options).environment(\.locale, locale)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        renderer.proposedSize = ProposedViewSize(options.format.size)
        return renderer.uiImage
    }
}

/// The finished card as a PNG, which keeps the transparent ground of the "clear" style.
struct ShareCardFile: Transferable {
    let png: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.png }.suggestedFileName("ATROX.png")
    }
}

/// Direct send to Instagram Stories (P084). Falls back to the share sheet where Instagram is missing.
@MainActor
enum InstagramStories {
    private static let scheme = "instagram-stories://share"

    /// Needs `instagram-stories` in LSApplicationQueriesSchemes.
    static var isAvailable: Bool {
        guard let url = URL(string: scheme) else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    /// The whole story, or with `asSticker` a layer the user puts on their own picture.
    static func share(_ image: UIImage, asSticker: Bool = false) {
        guard let png = image.pngData(), let url = URL(string: "\(scheme)?source_application=\(Bundle.main.bundleIdentifier ?? "")")
        else { return }
        UIPasteboard.general.setItems(
            [["com.instagram.sharedSticker.\(asSticker ? "stickerImage" : "backgroundImage")": png]], options: [.expirationDate: Date().addingTimeInterval(300)]
        )
        UIApplication.shared.open(url)
    }
}
