import SwiftUI

/// The logo: a heart in a viewfinder. It has its own colours, near black in the light appearance and grey in the dark one.
public struct LogoMark: View {
    private let size: CGFloat

    public init(size: CGFloat) { self.size = size }

    public var body: some View {
        Image("LogoMark", bundle: .module).resizable().scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
