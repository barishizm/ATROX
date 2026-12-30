import Foundation
import Observation
import SwiftData

/// Why a sync was asked for (logged; `localChange` skips the pass when nothing is pending).
public enum SyncTrigger: String, Sendable {
    case signIn, foreground, workoutFinished, networkRestored, localChange, periodic, manual, background, retry
}

/// When to sync and how to retry (P045). Values follow docs/02-MIMARI.md §2.4.
public struct SyncSchedule: Sendable {
    public var debounce: Duration = .seconds(3)
    public var periodic: Duration = .seconds(15 * 60)
    public var backoffBase: TimeInterval = 2
    public var backoffMax: TimeInterval = 5 * 60

    public init() {}

    /// Exponential backoff with "equal jitter": half the step is fixed, half random. `random` is in 0..<1.
    public func backoff(attempt: Int, random: Double) -> TimeInterval {
        let step = min(backoffMax, backoffBase * pow(2, Double(max(0, attempt))))
        return step / 2 + step / 2 * random
    }
}

/// Runs the `SyncEngine` for the signed-in user: on the app's triggers, one pass at a time, with backoff, the first
/// restore and the sign-out wipe. The Profile screen reads its status.
@MainActor
@Observable
public final class SyncCoordinator {
    public enum Phase: Equatable, Sendable {
        case idle
        case syncing
        case restoring(SyncProgress)
        /// The last pass hit a transient error; a retry is scheduled.
        case waitingToRetry
        case failed(String)
    }

    public private(set) var phase: Phase = .idle
    public private(set) var lastSyncedAt: Date?
    /// Goes up when a pass brought something from the server (and once the first restore is through). Screens reload on this:
    /// most passes, one at each return to the app, change nothing.
    public private(set) var pulledRevision = 0
    public private(set) var pendingCount = 0
    public private(set) var failedCount = 0
    public private(set) var userId: UUID?
    /// False when there is no server (no Supabase configuration, UI tests) or it does not know this user ("pretend signed in").
    public var isAvailable: Bool { engine != nil }

    @ObservationIgnored private let container: ModelContainer
    @ObservationIgnored private let metadata: SyncMetadataStore
    @ObservationIgnored private let makeEngine: @MainActor (UUID) -> SyncEngine?
    @ObservationIgnored private let schedule: SyncSchedule
    @ObservationIgnored private let sleep: @Sendable (Duration) async throws -> Void
    @ObservationIgnored private let random: @Sendable () -> Double
    @ObservationIgnored private let network: (@Sendable () -> AsyncStream<Bool>)?

    @ObservationIgnored private var engine: SyncEngine?
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var rerun: (trigger: SyncTrigger, retryFailed: Bool)?
    @ObservationIgnored private var attempt = 0
    @ObservationIgnored private var retryTask: Task<Void, Never>?
    @ObservationIgnored private var debounceTask: Task<Void, Never>?
    @ObservationIgnored private var periodicTask: Task<Void, Never>?
    @ObservationIgnored private var networkTask: Task<Void, Never>?
    /// Passes started, for tests.
    @ObservationIgnored public private(set) var passCount = 0
    /// Tries of the first restore since this account became the active one.
    public private(set) var restoreAttempts = 0

    public init(
        modelContainer: ModelContainer, metadata: SyncMetadataStore, schedule: SyncSchedule = SyncSchedule(),
        network: (@Sendable () -> AsyncStream<Bool>)? = nil,
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        random: @escaping @Sendable () -> Double = { Double.random(in: 0..<1) },
        makeEngine: @escaping @MainActor (UUID) -> SyncEngine?
    ) {
        container = modelContainer
        self.metadata = metadata
        self.schedule = schedule
        self.network = network
        self.sleep = sleep
        self.random = random
        self.makeEngine = makeEngine
    }

    // MARK: Session

    /// The user signed in (or the app started signed in). Rows of another account are removed first, so two accounts
    /// never mix; the user's own rows always stay, because some of them may not have reached the server yet. Then the
    /// first restore (or a normal pass) runs.
    public func activate(userId: UUID) async {
        guard self.userId != userId else { return }
        cancelTimers()
        let local = SyncLocalStore(modelContainer: container)
        do {
            try await local.wipeRows(notOwnedBy: userId)
        } catch {
            Log.sync.error("Another account's rows could not be removed: \(String(describing: error), privacy: .public)")
        }
        if await metadata.snapshot.ownerUserId != userId { await metadata.reset(owner: userId) }
        self.userId = userId
        restoreAttempts = 0
        engine = makeEngine(userId)
        lastSyncedAt = await metadata.snapshot.lastSyncedAt
        observeNetwork()
        await refreshCounts()
        request(.signIn)
    }

    /// Whether what the server has of this account is on the device: false from signing in until the first restore is through.
    /// Something missing before that is not deleted, only not here yet.
    public var hasEverything: Bool {
        get async {
            guard userId != nil else { return false }
            guard engine != nil else { return true }
            return await metadata.snapshot.restoreCompleted
        }
    }

    /// The same for one account, from the bookkeeping on the disk: known at launch, before `activate`.
    public func hasRestored(userId: UUID) async -> Bool {
        let known = await metadata.snapshot
        return known.ownerUserId == userId && known.restoreCompleted
    }

    /// Rows not yet on the server, shown in the sign-out warning. Without a server these are all of them.
    public func unsyncedCount() async -> Int {
        guard let userId, engine == nil else {
            await refreshCounts()
            return pendingCount + failedCount
        }
        let local = SyncLocalStore(modelContainer: container)
        return ((try? await local.count(.pending, userId: userId)) ?? 0) + ((try? await local.count(.failed, userId: userId)) ?? 0)
    }

    /// Sign-out: stops syncing and deletes the user's rows from this device (the server keeps them).
    /// `keepingUnsynced`: for a session that ended without the user's say (expired, revoked). Rows the server has not
    /// received yet stay on the device, with their owner recorded, so signing in again to the same account resumes
    /// the upload instead of losing them. Without unsynced rows the device is wiped as usual.
    public func signOut(keepingUnsynced: Bool = false) async {
        cancelTimers()
        networkTask?.cancel()
        networkTask = nil
        await running?.value
        // Without an engine nothing was ever sent, so nothing here has a copy elsewhere.
        var keep = keepingUnsynced && engine == nil
        if keepingUnsynced, engine != nil { keep = await unsyncedCount() > 0 }
        engine = nil
        userId = nil
        if !keep {
            try? await SyncLocalStore(modelContainer: container).wipeAll()
            await metadata.reset(owner: nil)
        }
        phase = .idle
        lastSyncedAt = nil
        pendingCount = 0
        failedCount = 0
    }

    // MARK: Triggers

    /// Starts a pass now, or right after the running one. A `manual` pass also retries failed rows.
    public func request(_ trigger: SyncTrigger) {
        guard engine != nil else { return }
        // Once per launch as well: what the server refused may be fine by now (its parent went through, the server moved on).
        let retryFailed = trigger == .manual || trigger == .signIn
        if running != nil {
            rerun = (trigger, (rerun?.retryFailed ?? false) || retryFailed)
            return
        }
        retryTask?.cancel()
        retryTask = nil
        running = Task { await self.loop(trigger, retryFailed: retryFailed) }
    }

    /// A local write happened: sync a few seconds after the last one.
    public func noteLocalChange() {
        guard engine != nil else { return }
        debounceTask?.cancel()
        debounceTask = Task { [sleep, schedule] in
            do { try await sleep(schedule.debounce) } catch { return }
            self.request(.localChange)
        }
    }

    public func appBecameActive() {
        request(.foreground)
        periodicTask?.cancel()
        periodicTask = Task { [sleep, schedule] in
            while !Task.isCancelled {
                do { try await sleep(schedule.periodic) } catch { return }
                self.request(.periodic)
            }
        }
    }

    public func appEnteredBackground() {
        periodicTask?.cancel()
        periodicTask = nil
    }

    /// One pass for `BGAppRefreshTask`; true when it finished without error.
    public func backgroundSync() async -> Bool {
        request(.background)
        await running?.value
        if case .idle = phase { return true }
        return false
    }

    /// Stops the pass in flight (the system is about to suspend the app); the rows stay pending for the next trigger.
    public func cancelRunning() {
        rerun = nil
        running?.cancel()
    }

    /// Waits for the running pass (tests, background task).
    public func waitUntilIdle() async {
        while let task = running { await task.value }
    }

    // MARK: Passes

    private func loop(_ first: SyncTrigger, retryFailed: Bool) async {
        var next: (trigger: SyncTrigger, retryFailed: Bool)? = (first, retryFailed)
        while let current = next, let engine {
            await pass(engine, trigger: current.trigger, retryFailed: current.retryFailed)
            next = rerun
            rerun = nil
        }
        running = nil
    }

    private func pass(_ engine: SyncEngine, trigger: SyncTrigger, retryFailed: Bool) async {
        // Edits to the workout in progress are locked and cannot be pushed: they must not wake the network every few seconds.
        if trigger == .localChange, (try? await engine.pushableCount()) == 0 { return }
        passCount += 1
        do {
            if await !metadata.snapshot.restoreCompleted {
                restoreAttempts += 1
                phase = .restoring(SyncProgress(done: 0, total: 0))
                let stream = AsyncStream<SyncProgress>.makeStream()
                let watcher = Task { for await value in stream.stream { self.phase = .restoring(value) } }
                do {
                    defer { stream.continuation.finish() }
                    try await engine.restore { stream.continuation.yield($0) }
                }
                await watcher.value
                pulledRevision += 1
            }
            phase = .syncing
            if try await engine.sync(retryFailed: retryFailed).pulled > 0 { pulledRevision += 1 }
            attempt = 0
            phase = .idle
            lastSyncedAt = await metadata.snapshot.lastSyncedAt
        } catch RemoteStoreError.transient(let reason) {
            Log.sync.info("Sync (\(trigger.rawValue, privacy: .public)) failed, will retry: \(reason, privacy: .public)")
            phase = .waitingToRetry
            scheduleRetry()
        } catch is CancellationError {
            phase = .idle
        } catch {
            Log.sync.error("Sync (\(trigger.rawValue, privacy: .public)) failed: \(String(describing: error), privacy: .public)")
            phase = .failed(String(describing: error))
        }
        await refreshCounts()
    }

    private func scheduleRetry() {
        let delay = schedule.backoff(attempt: attempt, random: random())
        attempt += 1
        retryTask?.cancel()
        retryTask = Task { [sleep] in
            do { try await sleep(.milliseconds(Int(delay * 1000))) } catch { return }
            self.request(.retry)
        }
    }

    private func refreshCounts() async {
        guard let engine else { return }
        pendingCount = (try? await engine.pendingCount()) ?? pendingCount
        failedCount = (try? await engine.failedCount()) ?? failedCount
    }

    private func observeNetwork() {
        networkTask?.cancel()
        guard let network else { return }
        networkTask = Task {
            var wasOnline = true
            for await online in network() {
                if online && !wasOnline { self.request(.networkRestored) }
                wasOnline = online
            }
        }
    }

    private func cancelTimers() {
        retryTask?.cancel()
        debounceTask?.cancel()
        periodicTask?.cancel()
        retryTask = nil
        debounceTask = nil
        periodicTask = nil
    }
}
