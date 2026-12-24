import DesignSystem
import SwiftUI

/// The photograph behind the coach's first screens: no person in it, the coach is an AI. On black the words stand on the
/// picture; in the light appearance it is a shorter picture above them.
struct CoachBackdrop: View {
    /// Moves the picture up where the words need more of the page.
    var lift: CGFloat = 0
    /// Height of the picture in the light appearance, as a part of the page's width.
    var lightHeight: CGFloat = 0.8
    /// The same on a short phone, as a part of the page's height: the words are dark in light and must start below the picture.
    var lightShortHeight: CGFloat = 0.36
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { proxy in
            if scheme == .dark {
                // Across a wide window the picture ends with the page, not far below it.
                let wide = proxy.size.width > proxy.size.height
                HeroPicture(art: .chalk, height: wide ? proxy.size.height * 0.8 : proxy.size.width * 1.25).offset(y: wide ? 0 : -lift)
                    // On a short screen the words reach up over the weights.
                    .opacity(proxy.size.height < 700 ? 0.4 : 1)
            } else {
                let share = proxy.size.width > proxy.size.height ? 0.28 : 1
                Color.black
                    .overlay { TrainingArt.chalk.image.resizable().scaledToFill() }
                    .frame(width: proxy.size.width, height: lightHeight(in: proxy, share: share))
                    .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: Radius.xl, bottomTrailingRadius: Radius.xl, style: .continuous))
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private func lightHeight(in proxy: GeometryProxy, share: CGFloat) -> CGFloat {
        // The largest text fills the page from the top: the picture is only the ground of the bars.
        if typeSize.isAccessibilitySize { return proxy.safeAreaInsets.top + HitTarget.minimum + Spacing.md }
        let height = min(proxy.size.width * lightHeight, proxy.size.height * share)
        return proxy.size.height < 700 ? min(height, proxy.size.height * lightShortHeight) : height
    }
}
