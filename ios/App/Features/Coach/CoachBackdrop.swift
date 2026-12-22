import DesignSystem
import SwiftUI

/// The photograph behind the coach's first screens: no person in it, the coach is an AI. Only in the dark appearance; on white
/// the picture would be a black block behind dark text.
struct CoachBackdrop: View {
    /// Moves the picture up where the words need more of the page.
    var lift: CGFloat = 0
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if scheme == .dark {
            GeometryReader { proxy in
                HeroPicture(art: .chalk, height: proxy.size.width * 1.25).offset(y: -lift)
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
    }
}
