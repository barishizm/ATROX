import CoachKit
import SwiftUI

/// Says what happens in the chat: VoiceOver does not see an answer, a failure or a banner arrive above the field it
/// stands on.
struct CoachAnnouncements: ViewModifier {
    let state: CoachSession.State
    let banner: CoachModel.Banner?
    @Environment(\.locale) private var locale

    func body(content: Content) -> some View {
        content
            .onChange(of: state) { old, new in if let key = Self.key(from: old, to: new) { say(key) } }
            .onChange(of: banner) { _, banner in if let banner { say(Self.key(for: banner)) } }
    }

    private func say(_ key: String) { AccessibilityNotification.Announcement(LocalizedText.string(key, locale: locale)).post() }

    static func key(from old: CoachSession.State, to new: CoachSession.State) -> String? {
        switch (old, new) {
        // Its own panel replaces the composer.
        case (_, .failed(.quotaExceeded)), (_, .failed(.cancelled)): nil
        case (_, .failed(let error)): key(for: error)
        case (.streaming, .idle), (.streaming, .awaitingProposalDecision): "coach.answered"
        default: nil
        }
    }

    static func key(for banner: CoachModel.Banner) -> String {
        switch banner {
        case .applied: "coach.banner.applied"
        case .applyFailed: "coach.banner.failed"
        case .memoryRemoved: "coach.banner.memoryRemoved"
        }
    }

    static func key(for error: CoachError) -> String {
        switch error {
        case .consentRequired: "coach.error.consent"
        case .rateLimited: "coach.error.rateLimited"
        case .duplicateMessage: "coach.error.duplicate"
        case .unavailable: "coach.error.unavailable"
        case .unauthorized: "coach.error.unauthorized"
        case .offline: "coach.error.offline"
        case .timeout: "coach.error.timeout"
        case .quotaExceeded, .cancelled, .invalidResponse, .server: "coach.error.generic"
        }
    }
}
