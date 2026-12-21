import DataKit
import Foundation

/// Pure rules for turning Health readings into local measurements.
enum HealthImport {
    /// Two weights this close (kg) on the same day are the same weigh-in.
    static let duplicateToleranceKg = 0.05
    /// How far back each automatic run reads once the first import is done: catches readings entered with an
    /// earlier date (a scale that syncs late, a weight typed into the Health app for last week).
    static let rereadDays = 90

    enum Action: Equatable {
        case add(MeasurementInput)
        /// The day already has a weigh-in, and Health's reading of that day is newer: it takes its weight.
        case update(id: UUID, MeasurementInput)
    }

    /// What to change locally, oldest day first. Only readings not in `seen` count, so a weigh-in the user deleted
    /// here does not come back. Keeps the app's one-weigh-in-per-day rule:
    /// - readings this app wrote itself are skipped (they exist locally already);
    /// - readings outside the accepted weight range are skipped;
    /// - one reading per day, the latest;
    /// - a day with a local weigh-in of (nearly) the same weight is left alone; one with a different weight takes
    ///   Health's reading when it is the later of the two (body fat and tape measurements stay).
    static func plan(
        samples: [HealthWeightSample], existing: [MeasurementSnapshot], seen: Set<UUID>, calendar: Calendar
    ) -> [Action] {
        let candidates = samples.filter {
            !seen.contains($0.id) && !$0.isFromThisApp && OnboardingRules.isValidWeight(kg: $0.weightKg)
        }
        let latestPerDay = Dictionary(grouping: candidates) { calendar.startOfDay(for: $0.date) }
            .compactMap { $0.value.max { $0.date < $1.date } }
            .sorted { $0.date < $1.date }
        return latestPerDay.compactMap { sample in
            guard let local = existing.first(where: { calendar.isDate($0.input.date, inSameDayAs: sample.date) }) else {
                return .add(MeasurementInput(date: sample.date, weightKg: sample.weightKg, source: .healthkit))
            }
            guard abs(sample.weightKg - local.input.weightKg) > duplicateToleranceKg, sample.date > local.input.date else {
                return nil
            }
            var input = local.input
            input.date = sample.date
            input.weightKg = sample.weightKg
            input.source = .healthkit
            return .update(id: local.id, input)
        }
    }

    /// Where to start reading: a year back for the first import, `rereadDays` back after that.
    static func startDate(firstImport: Bool, now: Date, calendar: Calendar) -> Date {
        let start = firstImport
            ? calendar.date(byAdding: .year, value: -1, to: now)
            : calendar.date(byAdding: .day, value: -rereadDays, to: now)
        return calendar.startOfDay(for: start ?? now)
    }
}

/// Whether a user connected Apple Health in this app, and which Health weight readings were already looked at.
/// Health hides whether read access was granted, so "connected" is the app's own record: set when the user pressed a
/// Health button and saw the permission sheet. Per user, as one device may hold several accounts.
struct HealthConnection: @unchecked Sendable {
    // UserDefaults is thread-safe.
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    func isConnected(userId: UUID) -> Bool {
        // The Calories screen kept its own flag before the import became automatic; it counts as connected.
        defaults.bool(forKey: connectedKey(userId)) || defaults.bool(forKey: "nutrition.healthEnergyAsked.\(userId.uuidString)")
    }

    func markConnected(userId: UUID) { defaults.set(true, forKey: connectedKey(userId)) }

    /// nil before the first import.
    func seenSamples(userId: UUID) -> Set<UUID>? {
        guard let stored = defaults.stringArray(forKey: seenKey(userId)) else { return nil }
        return Set(stored.compactMap(UUID.init(uuidString:)))
    }

    func setSeenSamples(_ ids: Set<UUID>, userId: UUID) {
        defaults.set(ids.map(\.uuidString), forKey: seenKey(userId))
    }

    private func connectedKey(_ userId: UUID) -> String { "health.connected.\(userId.uuidString)" }
    private func seenKey(_ userId: UUID) -> String { "health.seenWeights.\(userId.uuidString)" }
}

/// Copies new Health weigh-ins into the local measurements without a button press, once the user connected Health.
/// Runs on every Health change (also in the background, when Health wakes the app), at sign-in and when the app comes
/// to the foreground. One run at a time: a change during a run starts one more run after it.
actor HealthAutoImporter {
    private let health: any HealthService
    private let connection: HealthConnection
    private let measurements: @Sendable () -> (any MeasurementRepository)?
    private let currentUser: @Sendable () async -> UUID?
    private let now: @Sendable () -> Date
    private let calendar: Calendar
    /// Something on screen may be out of date: weigh-ins were imported, or Health's burned energy changed.
    private let onChange: @Sendable (HealthDataKind) async -> Void
    private var running: Task<Void, Never>?
    private var runAgain = false

    init(
        health: any HealthService, connection: HealthConnection = HealthConnection(),
        measurements: @escaping @Sendable () -> (any MeasurementRepository)?,
        currentUser: @escaping @Sendable () async -> UUID?,
        now: @escaping @Sendable () -> Date = { Date() }, calendar: Calendar = .current,
        onChange: @escaping @Sendable (HealthDataKind) async -> Void
    ) {
        self.health = health
        self.connection = connection
        self.measurements = measurements
        self.currentUser = currentUser
        self.now = now
        self.calendar = calendar
        self.onChange = onChange
    }

    /// Follows Health's changes until the stream ends (never, on a device with Health).
    func listen() async {
        for await change in health.changes() {
            switch change.kind {
            case .weight: await importWeights()
            case .activeEnergy: if await isConnected() { await onChange(.activeEnergy) }
            }
            change.finish()
        }
    }

    /// Imports what is new; returns once a run that started after this call is done (a call during a run waits for
    /// the one more run it asks for), so a background wake is not ended early.
    func importWeights() async {
        if let running {
            runAgain = true
            await running.value
            return
        }
        let run = Task { await drain() }
        running = run
        await run.value
    }

    private func drain() async {
        repeat {
            runAgain = false
            await runOnce()
        } while runAgain
        // No suspension between the last check and this: a caller arriving now starts a new run.
        running = nil
    }

    private func isConnected() async -> Bool {
        guard health.isAvailable, let userId = await currentUser() else { return false }
        return connection.isConnected(userId: userId)
    }

    private func runOnce() async {
        guard health.isAvailable, let userId = await currentUser(), connection.isConnected(userId: userId),
              let repository = measurements() else { return }
        let seen = connection.seenSamples(userId: userId)
        let start = HealthImport.startDate(firstImport: seen == nil, now: now(), calendar: calendar)
        let samples = await health.weightSamples(since: start)
        do {
            let existing = try await repository.all(userId: userId)
            let actions = HealthImport.plan(samples: samples, existing: existing, seen: seen ?? [], calendar: calendar)
            for action in actions {
                switch action {
                case .add(let input): try await repository.add(input, userId: userId)
                case .update(let id, let input): try await repository.update(id: id, with: input)
                }
            }
            // Only what this window returned: the list stays as long as the window, never growing past it.
            connection.setSeenSamples(Set(samples.map(\.id)), userId: userId)
            if !actions.isEmpty { await onChange(.weight) }
        } catch {
            // Nothing is marked seen, so the next change or foreground tries again.
            Log.app.error("Health import failed: \(error)")
        }
    }
}
