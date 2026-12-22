import DataKit
import Foundation
import Observation

/// The user's AI-sharing decision (P081, App Store 5.1.2(i)). One instance per user is shared by the coach tab and
/// Settings, so withdrawing in Settings switches the coach off immediately.
@MainActor
@Observable
final class CoachConsentModel {
    enum State: Equatable {
        case loading
        /// Never answered, or answered for an older text: the consent screen is shown.
        case needed
        /// "Şimdi değil" or withdrawn: the coach tab explains and offers to review.
        case declined
        case granted
    }

    let userId: UUID
    private(set) var state: State = .loading
    private(set) var failed = false
    /// The answer is on its way to the server, which must have it before the first request does.
    private(set) var isSaving = false
    @ObservationIgnored private let service: ConsentService
    /// Puts a granted consent on the server too (the coach endpoint decides there); nil without a server.
    @ObservationIgnored private let upload: (@Sendable (_ userId: UUID, _ version: String) async -> Bool)?

    init(
        service: ConsentService, userId: UUID,
        upload: (@Sendable (_ userId: UUID, _ version: String) async -> Bool)? = nil
    ) {
        self.service = service
        self.userId = userId
        self.upload = upload
    }

    var isGranted: Bool { state == .granted }

    func load() async {
        // A read error is treated as "ask": the coach must never run on an unknown consent.
        let status = (try? await service.aiSharingStatus(userId: userId)) ?? .notAsked
        state = Self.state(for: status)
    }

    func accept() async { await record(true) }

    /// "Şimdi değil" and "withdraw" are the same stored answer; the audit trail keeps every row.
    func decline() async { await record(false) }

    /// Re-opens the consent screen after a "not now".
    func reconsider() { if state == .declined { state = .needed } }

    private func record(_ granted: Bool) async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await service.setAISharing(granted, userId: userId)
            // A failed upload does not undo the answer; the coach's "agree again" button covers that case.
            if granted, let upload { _ = await upload(userId, ConsentVersions.current.aiSharing) }
            failed = false
            state = granted ? .granted : .declined
        } catch {
            failed = true
        }
    }

    nonisolated static func state(for status: ConsentStatus) -> State {
        switch status {
        case .granted: .granted
        case .declined: .declined
        case .notAsked, .outdated: .needed
        }
    }
}

/// Coach switches kept on the device.
enum CoachPreferences {
    /// Proactive comments (workout summary, weekly summary). On by default; still needs the AI consent (P083).
    static let proactiveKey = "coach.proactive"
}
