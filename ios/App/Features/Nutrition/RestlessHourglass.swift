import SwiftUI
import UIKit

/// The hourglass of a fast that has not begun: it shakes shortly every few seconds.
///
/// Turned by Core Animation. Any SwiftUI animation here, the system's `.wiggle` most of all (in its pauses too), had the frame of
/// the card and every text of the page painted anew for each frame.
struct RestlessHourglass: UIViewRepresentable {
    let color: Color
    let isStill: Bool

    func makeUIView(context: Context) -> UIImageView {
        // `DSFont.icon(.huge, weight: .regular)`
        let symbol = UIImage(systemName: "hourglass", withConfiguration: UIImage.SymbolConfiguration(textStyle: .largeTitle))
        let view = UIImageView(image: symbol)
        view.contentMode = .center
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        view.tintColor = UIColor(cgColor: color.resolve(in: context.environment).cgColor)
        if isStill {
            view.layer.removeAnimation(forKey: "shake")
        } else if view.layer.animation(forKey: "shake") == nil {
            view.layer.add(Self.shake, forKey: "shake")
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIImageView, context: Context) -> CGSize? { uiView.intrinsicContentSize }

    /// Three quarters of a second of movement, then four of rest.
    private static var shake: CAAnimation {
        let turns: [(at: Double, degrees: Double)] = [(0, 0), (4, 0), (4.12, 12), (4.3, -12), (4.46, 7), (4.6, -4), (4.75, 0)]
        let shake = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        shake.values = turns.map { $0.degrees * .pi / 180 }
        shake.keyTimes = turns.map { NSNumber(value: $0.at / 4.75) }
        shake.timingFunctions = turns.dropFirst().map { _ in CAMediaTimingFunction(name: .easeInEaseOut) }
        shake.duration = 4.75
        shake.repeatCount = .infinity
        // Still there when the app comes back from the background.
        shake.isRemovedOnCompletion = false
        return shake
    }
}
