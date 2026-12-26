import DataKit
import Foundation
import Synchronization

/// What Apple Health knows about the user's body. Every field is optional: the user may have shared only some of them.
struct HealthBodyProfile: Sendable, Equatable {
    var heightCm: Double?
    var weightKg: Double?
    var birthDate: Date?
    /// nil when Health has no value (or it is "other"/"not set").
    var sex: Sex?

    var isEmpty: Bool { heightCm == nil && weightKg == nil && birthDate == nil && sex == nil }
}

/// One body-mass reading from Health.
struct HealthWeightSample: Sendable, Equatable {
    /// Health's own id of the sample; the automatic import remembers which ones it has already looked at.
    let id: UUID
    let date: Date
    let weightKg: Double
    /// Written by this app earlier; never imported back (it already exists locally).
    let isFromThisApp: Bool

    init(id: UUID = UUID(), date: Date, weightKg: Double, isFromThisApp: Bool) {
        self.id = id
        self.date = date
        self.weightKg = weightKg
        self.isFromThisApp = isFromThisApp
    }
}

/// The kinds of Health data the app reads and follows for changes.
enum HealthDataKind: Sendable, CaseIterable {
    case weight
    case activeEnergy
}

/// Health gained (or lost) data of one kind. `finish` tells Health the change was handled, which lets a background
/// wake end; call it once, after the import.
struct HealthChange: Sendable {
    let kind: HealthDataKind
    let finish: @Sendable () -> Void
}

/// The app's door to Apple Health (P023). Health data stays on the device: it is never sent to the coach or to the
/// anonymous contribution as it is (docs/02-MIMARI.md §3.4).
///
/// No method throws: a missing HealthKit, a denied permission or a failed query all end as "no data", so callers
/// fall back to manual entry without special cases. (Health hides whether *read* access was granted.)
protocol HealthService: HealthWorkoutWriting {
    /// False on devices without Health (and in tests that stub it out).
    var isAvailable: Bool { get }
    /// Shows the system permission sheet if the user has not decided yet. Call it only after a button press.
    /// Returns false when Health is unavailable or the request failed; says nothing about what was granted.
    func requestAuthorization() async -> Bool
    /// Whether this app may write body weight. Never prompts.
    func canWriteWeight() async -> Bool
    func bodyProfile() async -> HealthBodyProfile
    /// Body-mass readings from `since` on, in any order.
    func weightSamples(since: Date) async -> [HealthWeightSample]
    @discardableResult
    func saveWeight(kilograms: Double, date: Date) async -> Bool
    /// Active energy burned over the calendar day of `day`, in kcal (resting energy is not included). nil when Health is
    /// unavailable; 0 when there is nothing or the user did not allow it (Health hides which).
    func activeEnergyBurned(on day: Date) async -> Double?
    /// Writes a water intake. `id` is the app's log id: writing the same one twice must not create a second sample.
    /// Asks for permission the first time (it is called from a button). Returns whether the sample is in Health.
    @discardableResult
    func saveWater(id: UUID, milliliters: Double, date: Date) async -> Bool
    /// Removes the water sample written for `id`; true when nothing is left in Health for it.
    @discardableResult
    func deleteWater(id: UUID) async -> Bool
    /// Writes a cardio session as a workout of its kind, without energy (it is only an estimate). `id` is the app's log id;
    /// a higher `version` replaces what was written before. Never prompts.
    @discardableResult
    func saveCardio(id: UUID, input: CardioInput, version: Int) async -> Bool
    /// Removes the workout written for `id`; true when nothing is left in Health for it.
    @discardableResult
    func deleteCardio(id: UUID) async -> Bool
    /// Every change to the kinds in `HealthDataKind` while the stream is consumed (one consumer). Health also reports
    /// once per kind when the stream starts. Empty and finished where Health does not exist.
    func changes() -> AsyncStream<HealthChange>
    /// Lets Health wake the app in the background when new readings arrive (needs the background-delivery
    /// entitlement). Harmless to call again; failures are only logged.
    func enableBackgroundDelivery() async
}

/// Used where Health does not exist: every button that needs it stays hidden.
struct UnavailableHealthService: HealthService {
    var isAvailable: Bool { false }
    func requestAuthorization() async -> Bool { false }
    func canWriteWeight() async -> Bool { false }
    func bodyProfile() async -> HealthBodyProfile { HealthBodyProfile() }
    func weightSamples(since: Date) async -> [HealthWeightSample] { [] }
    func saveWeight(kilograms: Double, date: Date) async -> Bool { false }
    func activeEnergyBurned(on day: Date) async -> Double? { nil }
    func saveWater(id: UUID, milliliters: Double, date: Date) async -> Bool { false }
    func deleteWater(id: UUID) async -> Bool { true }
    func saveCardio(id: UUID, input: CardioInput, version: Int) async -> Bool { false }
    func deleteCardio(id: UUID) async -> Bool { true }
    func saveWorkout(id: UUID, start: Date, end: Date) async -> UUID? { nil }
    func deleteWorkout(uuid: UUID) async -> Bool { false }
    func changes() -> AsyncStream<HealthChange> { AsyncStream { $0.finish() } }
    func enableBackgroundDelivery() async {}
}

/// In-memory Health for tests and UI tests (`-uitest-fake-health`).
actor FakeHealthService: HealthService {
    nonisolated let isAvailable: Bool
    private var authorizationGranted: Bool
    private var profile: HealthBodyProfile
    private var samples: [HealthWeightSample]
    private(set) var saved: [HealthWeightSample] = []
    /// App workout id -> Health UUID of the workouts written.
    private(set) var workouts: [UUID: UUID] = [:]
    private(set) var authorizationRequests = 0
    private let activeEnergy: Double
    /// App water log id -> ml written to Health.
    private(set) var waters: [UUID: Double] = [:]
    /// App cardio log id -> what was written to Health.
    private(set) var cardio: [UUID: CardioInput] = [:]
    private(set) var backgroundDeliveryEnabled = false
    /// One per `changes()` call still being consumed, as Health runs one set of observer queries per call.
    private nonisolated let listeners = ChangeListeners()

    init(
        isAvailable: Bool = true, authorizationGranted: Bool = true,
        profile: HealthBodyProfile = HealthBodyProfile(), samples: [HealthWeightSample] = [], activeEnergy: Double = 0
    ) {
        self.activeEnergy = activeEnergy
        self.isAvailable = isAvailable
        self.authorizationGranted = authorizationGranted
        self.profile = profile
        self.samples = samples
    }

    nonisolated func changes() -> AsyncStream<HealthChange> {
        let (stream, continuation) = AsyncStream.makeStream(of: HealthChange.self)
        let id = UUID()
        listeners.items.withLock { $0[id] = continuation }
        continuation.onTermination = { [listeners] _ in _ = listeners.items.withLock { $0.removeValue(forKey: id) } }
        return stream
    }

    /// How many `changes()` streams are being consumed.
    nonisolated var listenerCount: Int { listeners.items.withLock { $0.count } }

    func enableBackgroundDelivery() async { backgroundDeliveryEnabled = true }

    /// A reading entered in Health by someone else (a scale, the Health app); announces the change.
    func receive(_ sample: HealthWeightSample) {
        samples.append(sample)
        emit(.weight)
    }

    /// Announces a change of `kind`, as Health's observer query would.
    nonisolated func emit(_ kind: HealthDataKind, finish: @escaping @Sendable () -> Void = {}) {
        for continuation in listeners.items.withLock({ Array($0.values) }) {
            continuation.yield(HealthChange(kind: kind, finish: finish))
        }
    }

    func requestAuthorization() async -> Bool {
        authorizationRequests += 1
        return isAvailable
    }

    func canWriteWeight() async -> Bool { isAvailable && authorizationGranted }

    func bodyProfile() async -> HealthBodyProfile { authorizationGranted ? profile : HealthBodyProfile() }

    func weightSamples(since: Date) async -> [HealthWeightSample] {
        guard authorizationGranted else { return [] }
        return samples.filter { $0.date >= since }
    }

    func saveWeight(kilograms: Double, date: Date) async -> Bool {
        guard await canWriteWeight() else { return false }
        let sample = HealthWeightSample(date: date, weightKg: kilograms, isFromThisApp: true)
        saved.append(sample)
        samples.append(sample)
        return true
    }

    func activeEnergyBurned(on day: Date) async -> Double? { isAvailable ? (authorizationGranted ? activeEnergy : 0) : nil }

    func saveWater(id: UUID, milliliters: Double, date: Date) async -> Bool {
        guard isAvailable, authorizationGranted else { return false }
        waters[id] = milliliters
        return true
    }

    func deleteWater(id: UUID) async -> Bool {
        waters[id] = nil
        return true
    }

    func saveCardio(id: UUID, input: CardioInput, version: Int) async -> Bool {
        guard isAvailable, authorizationGranted else { return false }
        cardio[id] = input
        return true
    }

    func deleteCardio(id: UUID) async -> Bool {
        cardio[id] = nil
        return true
    }

    func saveWorkout(id: UUID, start: Date, end: Date) async -> UUID? {
        guard await canWriteWeight() else { return nil }
        if let existing = workouts[id] { return existing }
        let uuid = UUID()
        workouts[id] = uuid
        return uuid
    }

    func deleteWorkout(uuid: UUID) async -> Bool {
        workouts = workouts.filter { $0.value != uuid }
        return true
    }
}

/// The fake's open `changes()` streams.
private final class ChangeListeners: Sendable {
    let items = Mutex<[UUID: AsyncStream<HealthChange>.Continuation]>([:])
}
