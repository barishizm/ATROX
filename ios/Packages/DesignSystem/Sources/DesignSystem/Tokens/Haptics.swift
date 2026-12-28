#if canImport(UIKit)
import UIKit
#endif

/// Haptic feedback by meaning (docs/DESIGN.md, "Haptics"): one pattern per meaning and never two for one tap.
/// No-op where haptics are unavailable (macOS tests, previews).
@MainActor
public enum Haptics {
    public enum Kind: Sendable, CaseIterable {
        /// A button opens or starts something.
        case light
        /// Something is picked up: a long press is answered.
        case medium
        case heavy
        /// A value ticks: keypad digits, steps, pickers.
        case selection
        /// Done and saved.
        case success
        case warning, error
    }

    #if canImport(UIKit) && !os(visionOS)
    // Kept, so the Taptic Engine is awake for the second tap of a series instead of starting cold every time.
    private static let selection = UISelectionFeedbackGenerator()
    private static let notification = UINotificationFeedbackGenerator()
    private static let impacts: [Kind: UIImpactFeedbackGenerator] = [
        .light: UIImpactFeedbackGenerator(style: .light),
        .medium: UIImpactFeedbackGenerator(style: .medium),
        .heavy: UIImpactFeedbackGenerator(style: .heavy),
    ]
    #endif

    /// Wakes the engine for taps that are about to come (a keypad opening), so the first one is on time.
    public static func prepare(_ kind: Kind) {
        #if canImport(UIKit) && !os(visionOS)
        generator(kind).prepare()
        #endif
    }

    public static func play(_ kind: Kind) {
        guard isEnabled() else { return }
        #if canImport(UIKit) && !os(visionOS)
        switch kind {
        case .light, .medium, .heavy: impacts[kind]?.impactOccurred()
        case .selection: selection.selectionChanged()
        case .success: notification.notificationOccurred(.success)
        case .warning: notification.notificationOccurred(.warning)
        case .error: notification.notificationOccurred(.error)
        }
        generator(kind).prepare()
        #endif
    }

    #if canImport(UIKit) && !os(visionOS)
    private static func generator(_ kind: Kind) -> UIFeedbackGenerator {
        switch kind {
        case .light, .medium, .heavy: impacts[kind] ?? selection
        case .selection: selection
        case .success, .warning, .error: notification
        }
    }
    #endif
}
