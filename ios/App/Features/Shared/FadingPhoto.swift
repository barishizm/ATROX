import DesignSystem
import SwiftUI

/// A photograph across the top of a page, under the status bar: it stretches when the page is pulled down, and its lower edge fades
/// into the page's ground. For what is eaten; a training day has `PhotoHero`.
struct FadingPhoto<Picture: View>: View {
    let height: CGFloat
    @ViewBuilder let picture: () -> Picture

    var body: some View {
        Color.clear
            .frame(height: height)
            .overlay { picture() }
            .overlay(alignment: .bottom) {
                // Words stand on its lower half, dark ones in the light appearance.
                LinearGradient(
                    stops: [
                        .init(color: DSColor.background.opacity(0), location: 0),
                        .init(color: DSColor.background.opacity(0.8), location: 0.5),
                        .init(color: DSColor.background, location: 0.9),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                .frame(height: 180)
            }
            .overlay(alignment: .top) {
                LinearGradient(colors: [.black.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 120)
            }
            .clipped()
            .visualEffect { [height] content, proxy in
                let pull = max(0, proxy.frame(in: .scrollView).minY)
                return content.scaleEffect(1 + pull / height, anchor: .bottom)
            }
            .accessibilityHidden(true)
    }
}
