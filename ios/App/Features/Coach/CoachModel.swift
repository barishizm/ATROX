import CoachKit
import DataKit
import DesignSystem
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
    /// What stands out in the person's own training: the first starter asks about it.
    private(set) var topic: InsightItem?
    var draft = ""
    /// Photos (up to `maxPhotos`) and at most one file waiting in the composer; they go out with the next message.
    private(set) var attachments: [CoachAttachment] = []
    /// "Think harder" from the attach menu: the coach's next messages ask for DeepSeek's thinking mode until it is
    /// turned off again. Pro only; the server ignores the flag on the free tier.
    var thinkHarder = false
    var banner: Banner?
    /// The past conversation on screen whose messages are not on this device; `failed` once the server did not answer.
    private var unloaded: (thread: CoachThread, failed: Bool)?

    @ObservationIgnored private let repository: CoachRepository
    @ObservationIgnored private let applier: ProposalApplier?
    @ObservationIgnored private let locale: Locale
    /// Records the AI-sharing consent again and pushes it to the server; false when it could not be stored.
    @ObservationIgnored private let reconsent: (@MainActor () async -> Bool)?
    @ObservationIgnored private let loadQuota: (@MainActor () async -> CoachQuota?)?
    @ObservationIgnored private let loadFirstName: (@MainActor () async -> String?)?
    @ObservationIgnored private let loadTopic: (@MainActor () async -> InsightItem?)?
    /// An accepted suggestion changed the programs; the Workout tab reloads them.
    @ObservationIgnored private let programsChanged: @MainActor () -> Void
    @ObservationIgnored private var monitor: Task<Void, Never>?

    init(
        session: CoachSession, repository: CoachRepository, applier: ProposalApplier?, locale: Locale,
        reconsent: (@MainActor () async -> Bool)? = nil,
        loadQuota: (@MainActor () async -> CoachQuota?)? = nil,
        loadFirstName: (@MainActor () async -> String?)? = nil,
        loadTopic: (@MainActor () async -> InsightItem?)? = nil,
        programsChanged: @escaping @MainActor () -> Void = {}
    ) {
        self.session = session
        self.repository = repository
        self.applier = applier
        self.locale = locale
        self.reconsent = reconsent
        self.loadQuota = loadQuota
        self.loadFirstName = loadFirstName
        self.loadTopic = loadTopic
        self.programsChanged = programsChanged
    }

    /// Who is greeted and what the first starter is about. Read on every appearance: both are local, and either may have
    /// changed in another tab meanwhile.
    func refreshOpening() async {
        let name = await loadFirstName?()?.trimmingCharacters(in: .whitespacesAndNewlines)
        let found = await loadTopic?()
        firstName = name?.isEmpty == false ? name : nil
        topic = found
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
        guard isOnline, session.canSend, !isOverLimit, threadPage == nil else { return false }
        return CoachSession.sendable(draft) != nil || !attachments.isEmpty
    }

    /// Photos per message for this account: free 2, Pro 4 (the server enforces the same).
    var maxPhotos: Int { CoachAttachment.maxPhotos(for: session.quota?.tier) }
    var photoCount: Int { attachments.filter(\.isPhoto).count }
    var photoSlotsLeft: Int { max(0, maxPhotos - photoCount) }

    /// Adds photos while there is room (extra ones are dropped); a file replaces the file already there.
    func attach(_ new: [CoachAttachment]) {
        for item in new {
            if item.isPhoto {
                guard photoSlotsLeft > 0 else { continue }
                attachments.append(item)
            } else {
                attachments.removeAll { !$0.isPhoto }
                attachments.append(item)
            }
        }
    }

    func removeAttachment(at index: Int) {
        guard attachments.indices.contains(index) else { return }
        attachments.remove(at: index)
    }

    /// The photos kept on this device for a sent message (history).
    func photos(for messageId: UUID) async -> [Data] { await repository.photos(messageId: messageId) }
    var characterCount: Int { draft.trimmingCharacters(in: .whitespacesAndNewlines).count }
    var isOverLimit: Bool { characterCount > CoachSession.maxMessageLength }

    /// The quota is used up: the composer is replaced by the reset time (and the Pro call for free users).
    var quotaExhausted: Bool {
        if case .failed(.quotaExceeded) = session.state { return true }
        return session.quota.map { $0.remaining <= 0 } ?? false
    }

    func send() {
        guard canSend, let text = CoachSession.sendable(draft) ?? attachments.first.map(defaultLine) else { return }
        let sent = attachments
        draft = ""
        attachments = []
        AppAnalytics.shared.send(.coachMessageSent)
        deliver(text, attachments: sent)
    }

    /// Whether a starter prompt can go out now (online, consented, not streaming, quota left); the draft may be empty.
    var canSendSuggestion: Bool { isOnline && session.canSend && !isOverLimit }

    /// Sends one of the empty screen's starter prompts as the user's own message, in the app's language.
    func sendSuggestion(_ suggestion: CoachSuggestion) {
        guard canSendSuggestion else { return }
        draft = LocalizedText.string(suggestion.promptKey, locale: locale, arguments: [])
        send()
    }

    /// Asks about what stands out in the person's own training.
    func sendTopic() {
        guard canSendSuggestion, let topic else { return }
        draft = topic.coachPrompt
        send()
    }

    /// What attachments sent without text say, so the coach knows what is asked.
    private func defaultLine(for first: CoachAttachment) -> String {
        if photoCount(in: attachments) > 1 { return LocalizedText.string("coach.attach.default.photos", locale: locale, arguments: []) }
        switch first {
        case .image: return LocalizedText.string("coach.attach.default.photo", locale: locale, arguments: [])
        case .document: return LocalizedText.string("coach.attach.default.file", locale: locale, arguments: [])
        }
    }

    private func photoCount(in list: [CoachAttachment]) -> Int { list.filter(\.isPhoto).count }

    /// Free accounts get the paywall from "Think harder"; an unknown tier (no quota seen yet) may try, the server decides.
    var canThinkHarder: Bool { session.quota?.tier != .free }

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

    private func deliver(_ text: String, attachments: [CoachAttachment] = []) {
        banner = nil
        session.send(text, attachments: attachments, thinking: thinkHarder && canThinkHarder)
        // The history keeps the photos' previews on this device (the server keeps only a marker).
        let previews = attachments.compactMap { attachment -> Data? in
            guard case .image(_, let preview) = attachment else { return nil }
            return preview
        }
        if !previews.isEmpty, let sent = session.messages.last(where: { $0.role == .user })?.id {
            Task { [repository] in await repository.savePhotos(previews, messageId: sent) }
        }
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
            if outcome != .nothingToChange { programsChanged() }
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
        attachments = []
    }

    enum ThreadPage: Equatable { case loading, failed }

    /// Set while the open conversation has nothing to show yet: it must not look like a new, empty one.
    var threadPage: ThreadPage? {
        guard let unloaded, session.threadId == unloaded.thread.id, session.messages.isEmpty else { return nil }
        return unloaded.failed ? .failed : .loading
    }

    /// Shows what is on the device and returns; what the server knows follows on its own.
    func open(_ thread: CoachThread) async {
        let cached = await repository.cachedMessages(threadId: thread.id)
        session.open(threadId: thread.id, messages: cached)
        unloaded = cached.isEmpty ? (thread, false) : nil
        Task { await refreshOpen(thread) }
    }

    func reopen() {
        guard let thread = unloaded?.thread else { return }
        unloaded = (thread, false)
        Task { await refreshOpen(thread) }
    }

    private func refreshOpen(_ thread: CoachThread) async {
        let fresh = try? await repository.refreshMessages(threadId: thread.id)
        guard !session.isBusy, session.threadId == thread.id else { return }
        if let fresh {
            session.open(threadId: thread.id, messages: fresh)
            unloaded = nil
        } else if unloaded != nil {
            unloaded = (thread, true)
        }
    }

    /// True when the server took it. These changes happen on the server first, so without one nothing changes, and the
    /// person has to hear that: a history they believe deleted must not still be there.
    @discardableResult
    func rename(_ thread: CoachThread, to title: String) async -> Bool {
        let done = (try? await repository.rename(threadId: thread.id, title: title)) != nil
        threads = await repository.cachedThreads()
        return done
    }

    @discardableResult
    func delete(_ thread: CoachThread) async -> Bool {
        guard (try? await repository.delete(threadId: thread.id)) != nil else { return false }
        Haptics.play(HapticMoment.removed)
        threads = await repository.cachedThreads()
        if session.threadId == thread.id { session.startNewThread() }
        return true
    }

    @discardableResult
    func deleteAll() async -> Bool {
        guard (try? await repository.deleteAll()) != nil else { return false }
        Haptics.play(HapticMoment.removed)
        threads = []
        session.startNewThread()
        return true
    }
}
