import SwiftUI

/// The letter of the logo, standing still. Black in the light appearance, white in the dark one, or the colour around it.
public struct LogoMark: View {
    private let size: CGFloat

    public init(size: CGFloat) { self.size = size }

    public var body: some View {
        Image("LogoMark", bundle: .module).resizable().scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
