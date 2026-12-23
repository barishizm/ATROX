#if DEBUG
import SwiftUI

/// `-debug-window 951x669`: draws the app in a window of that size, scaled down to fit, to look at the screens of an
/// iPhone Duo (466x678 closed, 951x669 open) on any simulator. Sheets still come up on the real screen.
struct DebugWindow: ViewModifier {
    static let size: CGSize? = {
        let parts = (UserDefaults.standard.string(forKey: "debug-window") ?? "").split(separator: "x").compactMap { Double($0) }
        return parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : nil
    }()

    func body(content: Content) -> some View {
        if let size = Self.size {
            GeometryReader { proxy in
                let scale = min(proxy.size.width / size.width, proxy.size.height / size.height)
                content
                    .environment(\.horizontalSizeClass, size.width > 600 ? .regular : .compact)
                    .frame(width: size.width, height: size.height)
                    .clipped()
                    .scaleEffect(scale, anchor: .topLeading)
                    .frame(width: size.width * scale, height: size.height * scale, alignment: .topLeading)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .ignoresSafeArea()
            .statusBarHidden()
            .background(Color.gray.ignoresSafeArea())
        } else {
            content
        }
    }
}
#endif
