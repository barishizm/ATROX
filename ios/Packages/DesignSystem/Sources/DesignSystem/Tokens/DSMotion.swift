import SwiftUI

/// The five curves of the app (docs/DESIGN.md, "Motion"). Pass them to `withMotion` / `dsAnimation`, which respect
/// Reduce Motion; SwiftLint rejects curves written by hand in the app.
public enum DSMotion {
    /// The finger is on it.
    public static let press = Animation.snappy(duration: 0.15)
    /// Something changed where it is: a check, a selection, a colour, a number.
    public static let state = Animation.snappy(duration: 0.2)
    /// Something moved, came or went: bars, rows, scrolling to the next set.
    public static let move = Animation.snappy(duration: 0.35)
    /// Data drawn when it appears or changes: score, ring, chart.
    public static let draw = Animation.easeOut(duration: 0.7)
    /// Records, streaks, ranks: the only curve that overshoots.
    public static let celebrate = Animation.spring(response: 0.5, dampingFraction: 0.65)

    /// Back and forth for as long as something is going on (thinking, a mascot breathing). `period` is one way.
    public static func loop(_ period: Double) -> Animation {
        .easeInOut(duration: period).repeatForever(autoreverses: true)
    }
}

extension AnyTransition {
    /// A bar or panel that lives on the bottom edge: rises from below the screen and goes back there. The extra offset
    /// covers its background under the home indicator, which `.move` alone leaves behind for a frame.
    public static var dsDock: AnyTransition {
        .move(edge: .bottom).combined(with: .offset(y: Spacing.xxl))
    }
}
