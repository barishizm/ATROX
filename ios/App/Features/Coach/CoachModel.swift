import CoachKit
import DataKit
import Foundation
import Observation

/// What the coach tab needs from the app, built once by the container.
struct CoachDependencies: Sendable {
    let chat: any CoachChatService
    let repository: CoachRepository
    /// Proactive comments (P083); nil when the server is not configured.
    let digest: (any CoachDigestService)?
    /// Puts the AI-sharing consent on the server (the coach endpoint checks it there); nil without a server.
    let uploadAISharingConsent: (@Sendable (_ userId: UUID, _ version: String) async -> Bool)?
    /// How many messages the account has left today, read from the server; nil without a server.
    let loadQuota: (@Sendable (_ userId: UUID) async -> CoachQuota?)?
    /// Meal photo and text analysis (`food-analyze`); nil when the server is not configured.
    let food: (any FoodAnalyzeService)?

    init(
        chat: any CoachChatService, repository: CoachRepository, digest: (any CoachDigestService)? = nil,
        uploadAISharingConsent: (@Sendable (_ userId: UUID, _ version: String) async -> Bool)? = nil,
        loadQuota: (@Sendable (_ userId: UUID) async -> CoachQuota?)? = nil,
        food: (any FoodAnalyzeService)? = nil
    ) {
        self.chat = chat
        self.repository = repository
        self.digest = digest
        self.uploadAISharingConsent = uploadAISharingConsent
        self.loadQuota = loadQuota
        self.food = food
    }
}

/// The coach tab (P080): one open conversation, the list of conversations and proposal decisions.
///
/// Every launch starts on a fresh conversation: the model lives as long as the app process, so leaving the tab and
/// coming back keeps the chat, while past conversations stay one tap away in the history sheet.
@MainActor
@Observable
final class CoachModel {
    enum Banner: Equatable {
        /// A proposal was applied; `routineId` lets the user jump to it.
        case applied(routineId: UUID?)
        case applyFailed
        case memoryRemoved
    }

    let session: CoachSession
    private(set) var threads: [CoachThread] = []
    private(set) var isOnline = true
    private(set) var isLoadingThreads = false
    /// The first name from the profile, for the greeting; nil when the user has not given one.
    private(set) var firstName: String?
    var draft = ""
    /// The photo or file waiting in the composer; it goes out with the next message.
    var attachment: CoachAttachment?
    var banner: Banner?

    @ObservationIgnored private let repository: CoachRepository
    @ObservationIgnored private let applier: ProposalApplier?
    @ObservationIgnored private let locale: Locale
    /// Records the AI-sharing consent again and pushes it to the server; false when it could not be stored.
    @ObservationIgnored private let reconsent: (@MainActor () async -> Bool)?
    @ObservationIgnored private let loadQuota: (@MainActor () async -> CoachQuota?)?
    @ObservationIgnored private let loadFirstName: (@MainActor () async -> String?)?
    @ObservationIgnored private var monitor: Task<Void, Never>?

    init(
        session: CoachSession, repository: CoachRepository, applier: ProposalApplier?, locale: Locale,
        reconsent: (@MainActor () async -> Bool)? = nil,
        loadQuota: (@MainActor () async -> CoachQuota?)? = nil,
        loadFirstName: (@MainActor () async -> String?)? = nil
    ) {
        self.session = session
        self.repository = repository
        self.applier = applier
        self.locale = locale
        self.reconsent = reconsent
        self.loadQuota = loadQuota
        self.loadFirstName = loadFirstName
    }

    /// Read on every appearance: a local read, and the name may have been edited in the profile meanwhile.
    func refreshName() async {
        let name = await loadFirstName?()?.trimmingCharacters(in: .whitespacesAndNewlines)
        firstName = name?.isEmpty == false ? name : nil
    }

    /// First appearance: the history list shows what is cached at once, then the server catches up. No conversation
    /// is opened: a launch always begins with an empty one.
    func start() async {
        threads = await repository.cachedThreads()
        await refresh()
        await refreshQuota()
    }

    /// The allowance belongs to the account: show what the server says even before the first message on this device.
    func refreshQuota() async {
        guard let loadQuota, let quota = await loadQuota() else { return }
        session.preloadQuota(quota)
    }

    func refresh() async {
        isLoadingThreads = true
        defer { isLoadingThreads = false }
        guard let fresh = try? await repository.refreshThreads() else { return }
        threads = fresh
        if !session.isBusy, let id = session.threadId, let messages = try? await repository.refreshMessages(threadId: id) {
            session.open(threadId: id, messages: messages)
        }
    }

    /// Tracks the connection so an offline coach shows a clear state instead of a failing send.
    func watchConnectivity() async {
        for await online in NetworkPathMonitor.updates() { isOnline = online }
    }

    // MARK: Sending

    /// Text, or an attachment on its own (it then goes out with a short default line).
    var canSend: Bool {
        guard isOnline, session.canSend, !isOverLimit else { return false }
        return CoachSession.sendable(draft) != nil || attachment != nil
    }
    var characterCount: Int { draft.trimmingCharacters(in: .whitespacesAndNewlines).count }
    var isOverLimit: Bool { characterCount > CoachSession.maxMessageLength }

    /// The quota is used up: the composer is replaced by the reset time (and the Pro call for free users).
    var quotaExhausted: Bool {
        if case .failed(.quotaExceeded) = session.state { return true }
        return session.quota.map { $0.remaining <= 0 } ?? false
    }

    func send() {
        guard canSend, let text = CoachSession.sendable(draft) ?? attachment.map(defaultLine) else { return }
        let sent = attachment
        draft = ""
        attachment = nil
        AppAnalytics.shared.send(.coachMessageSent)
        deliver(text, attachment: sent)
    }

    /// What an attachment sent without text says, so the coach knows what is asked.
    private func defaultLine(for attachment: CoachAttachment) -> String {
        switch attachment {
        case .image: LocalizedText.string("coach.attach.default.photo", locale: locale, arguments: [])
        case .document: LocalizedText.string("coach.attach.default.file", locale: locale, arguments: [])
        }
    }

    func stop() {
        session.cancel()
        remember()
    }

    func retry() {
        session.retry()
        Task { [weak self] in
            await self?.session.settle()
            self?.remember()
        }
    }

    /// The server said the consent is missing although the app has it: store the answer again, then send the same
    /// message once more so the user does not have to type it twice.
    var canReconsent: Bool { reconsent != nil }

    func reconsentAndResend() {
        guard let reconsent else { return }
        Task { [weak self] in
            guard await reconsent(), let self else { return }
            session.retry()
            await session.settle()
            remember()
        }
    }

    private func deliver(_ text: String, attachment: CoachAttachment? = nil) {
        banner = nil
        session.send(text, attachment: attachment)
        Task { [weak self] in
            await self?.session.settle()
            self?.remember()
        }
    }

    /// The conversation is cached right after each turn, so closing the app never loses what was on screen.
    private func remember() {
        guard let id = session.threadId else { return }
        let messages = session.messages
        let title = messages.first { $0.role == .user }.map { String($0.text.prefix(60)) }
        Task { [weak self] in
            guard let self else { return }
            await repository.remember(threadId: id, messages: messages, title: title)
            threads = await repository.cachedThreads()
        }
    }

    // MARK: Proposals

    func apply(_ proposal: CoachProposal, thenEdit: Bool = false) async {
        guard let applier else {
            banner = .applyFailed
            return
        }
        do {
            let outcome = try await applier.apply(proposal)
            decide(proposal, thenEdit ? .edited : .applied)
            AppAnalytics.shared.send(.coachSuggestionDecided(.applied))
            switch outcome {
            case .routineCreated(let id, _), .routineChanged(let id, _): banner = .applied(routineId: id)
            case .goalUpdated, .nothingToChange: banner = .applied(routineId: nil)
            }
        } catch {
            banner = .applyFailed
        }
    }

    func reject(_ proposal: CoachProposal) {
        AppAnalytics.shared.send(.coachSuggestionDecided(.rejected))
        decide(proposal, .rejected)
    }

    /// "Geri al" on the memory notice: the note is deleted for good.
    func undoMemory(_ proposal: CoachProposal) async {
        guard let id = proposal.data["memory_id"]?.string.flatMap(UUID.init(uuidString:)) else { return }
        do {
            try await repository.deleteMemory(id: id)
            decide(proposal, .undone)
            banner = .memoryRemoved
        } catch {
            banner = .applyFailed
        }
    }

    private func decide(_ proposal: CoachProposal, _ decision: CoachProposal.Decision) {
        session.decide(proposalID: proposal.id, decision)
        remember()
    }

    // MARK: Conversations

    func newConversation() {
        session.startNewThread()
        banner = nil
        attachment = nil
    }

    func open(_ thread: CoachThread) async {
        let cached = await repository.cachedMessages(threadId: thread.id)
        session.open(threadId: thread.id, messages: cached)
        if let fresh = try? await repository.refreshMessages(threadId: thread.id), !session.isBusy, session.threadId == thread.id {
            session.open(threadId: thread.id, messages: fresh)
        }
    }

    func rename(_ thread: CoachThread, to title: String) async {
        try? await repository.rename(threadId: thread.id, title: title)
        threads = await repository.cachedThreads()
    }

    func delete(_ thread: CoachThread) async {
        guard (try? await repository.delete(threadId: thread.id)) != nil else { return }
        threads = await repository.cachedThreads()
        if session.threadId == thread.id { session.startNewThread() }
    }

    func deleteAll() async {
        guard (try? await repository.deleteAll()) != nil else { return }
        threads = []
        session.startNewThread()
    }
}
