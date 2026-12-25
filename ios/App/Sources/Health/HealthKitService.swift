import DataKit
import Foundation
import HealthKit

/// Real Apple Health access. Reads: height, body mass, date of birth, biological sex, active energy burned.
/// Writes: body mass, workouts (strength training, P041; cardio) and water intake.
final class HealthKitService: HealthService, @unchecked Sendable {
    // HKHealthStore is thread-safe; the type itself is not marked Sendable.
    private let store = HKHealthStore()

    private static let height = HKQuantityType(.height)
    private static let bodyMass = HKQuantityType(.bodyMass)
    private static let activeEnergy = HKQuantityType(.activeEnergyBurned)
    private static let dietaryWater = HKQuantityType(.dietaryWater)
    private static let kilogram = HKUnit.gramUnit(with: .kilo)

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func requestAuthorization() async -> Bool {
        guard isAvailable else { return false }
        let read: Set<HKObjectType> = [
            Self.height, Self.bodyMass, Self.activeEnergy,
            HKCharacteristicType(.dateOfBirth), HKCharacteristicType(.biologicalSex)
        ]
        let share: Set<HKSampleType> = [Self.bodyMass, Self.dietaryWater, HKObjectType.workoutType()]
        do {
            try await store.requestAuthorization(toShare: share, read: read)
            return true
        } catch {
            Log.app.error("Health authorization failed: \(error)")
            return false
        }
    }

    func canWriteWeight() async -> Bool {
        isAvailable && store.authorizationStatus(for: Self.bodyMass) == .sharingAuthorized
    }

    func bodyProfile() async -> HealthBodyProfile {
        guard isAvailable else { return HealthBodyProfile() }
        async let height = latestValue(of: Self.height, unit: .meterUnit(with: .centi))
        async let weight = latestValue(of: Self.bodyMass, unit: Self.kilogram)
        let birthDate = (try? store.dateOfBirthComponents()).flatMap { Calendar(identifier: .gregorian).date(from: $0) }
        let sex: Sex? = switch (try? store.biologicalSex())?.biologicalSex {
        case .male: .male
        case .female: .female
        default: nil
        }
        return await HealthBodyProfile(heightCm: height, weightKg: weight, birthDate: birthDate, sex: sex)
    }

    func weightSamples(since: Date) async -> [HealthWeightSample] {
        guard isAvailable else { return [] }
        let predicate = HKQuery.predicateForSamples(withStart: since, end: nil)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: Self.bodyMass, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 500
        )
        do {
            return try await descriptor.result(for: store).map {
                HealthWeightSample(
                    id: $0.uuid, date: $0.endDate, weightKg: $0.quantity.doubleValue(for: Self.kilogram),
                    isFromThisApp: $0.sourceRevision.source == HKSource.default()
                )
            }
        } catch {
            Log.app.error("Health weight query failed: \(error)")
            return []
        }
    }

    func saveWeight(kilograms: Double, date: Date) async -> Bool {
        guard await canWriteWeight() else { return false }
        let sample = HKQuantitySample(
            type: Self.bodyMass, quantity: HKQuantity(unit: Self.kilogram, doubleValue: kilograms), start: date, end: date
        )
        do {
            try await store.save(sample)
            return true
        } catch {
            Log.app.error("Health weight save failed: \(error)")
            return false
        }
    }

    func activeEnergyBurned(on day: Date) async -> Double? {
        guard isAvailable else { return nil }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return 0 }
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: Self.activeEnergy, predicate: HKQuery.predicateForSamples(withStart: start, end: end)),
            options: .cumulativeSum
        )
        do {
            return try await descriptor.result(for: store)?.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
        } catch {
            Log.app.error("Health active energy query failed: \(error)")
            return 0
        }
    }

    func saveWater(id: UUID, milliliters: Double, date: Date) async -> Bool {
        guard isAvailable, milliliters > 0 else { return false }
        // First glass logged: ask once. Health shows the sheet only for types the user has not decided on.
        if store.authorizationStatus(for: Self.dietaryWater) == .notDetermined { _ = await requestAuthorization() }
        guard store.authorizationStatus(for: Self.dietaryWater) == .sharingAuthorized else { return false }
        // The sync identifier makes a second write of the same log replace the first instead of doubling it.
        let sample = HKQuantitySample(
            type: Self.dietaryWater, quantity: HKQuantity(unit: .literUnit(with: .milli), doubleValue: milliliters), start: date, end: date,
            metadata: [HKMetadataKeySyncIdentifier: id.uuidString, HKMetadataKeySyncVersion: 1]
        )
        do {
            try await store.save(sample)
            return true
        } catch {
            Log.app.error("Health water save failed: \(error)")
            return false
        }
    }

    func deleteWater(id: UUID) async -> Bool {
        guard isAvailable else { return false }
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(
                type: Self.dietaryWater,
                predicate: HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [id.uuidString])
            )],
            sortDescriptors: [], limit: nil
        )
        do {
            for sample in try await descriptor.result(for: store) { try await store.delete(sample) }
            return true
        } catch {
            Log.app.error("Health water delete failed: \(error)")
            return false
        }
    }

    func saveWorkout(id: UUID, start: Date, end: Date) async -> UUID? {
        guard isAvailable, store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { return nil }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .traditionalStrengthTraining
        configuration.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        do {
            try await builder.beginCollection(at: start)
            // The sync identifier makes Health treat a second write of the same workout as the same record.
            try await builder.addMetadata([HKMetadataKeySyncIdentifier: id.uuidString, HKMetadataKeySyncVersion: 1])
            try await builder.endCollection(at: max(end, start))
            return try await builder.finishWorkout()?.uuid
        } catch {
            Log.app.error("Health workout save failed: \(error)")
            return nil
        }
    }

    func saveCardio(id: UUID, input: CardioInput, version: Int) async -> Bool {
        guard isAvailable, store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { return false }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = Self.activity(of: input.kind)
        // A swim needs a place: open water or a pool.
        if input.kind == .swim { configuration.swimmingLocationType = .unknown }
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        do {
            try await builder.beginCollection(at: input.startedAt)
            try await builder.addMetadata([HKMetadataKeySyncIdentifier: id.uuidString, HKMetadataKeySyncVersion: version])
            try await builder.endCollection(at: input.startedAt.addingTimeInterval(Double(input.minutes) * 60))
            return try await builder.finishWorkout() != nil
        } catch {
            Log.app.error("Health cardio save failed: \(error)")
            return false
        }
    }

    func deleteCardio(id: UUID) async -> Bool {
        guard isAvailable else { return false }
        let written = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [id.uuidString])
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout(written)], sortDescriptors: [], limit: nil)
        do {
            for workout in try await descriptor.result(for: store) { try await store.delete(workout) }
            return true
        } catch {
            Log.app.error("Health cardio delete failed: \(error)")
            return false
        }
    }

    private static func activity(of kind: CardioKind) -> HKWorkoutActivityType {
        switch kind {
        case .walk: .walking
        case .run: .running
        case .bike: .cycling
        case .elliptical: .elliptical
        case .row: .rowing
        case .stairs: .stairClimbing
        case .rope: .jumpRope
        case .swim: .swimming
        case .other: .mixedCardio
        }
    }

    func deleteWorkout(uuid: UUID) async -> Bool {
        guard isAvailable else { return false }
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForObject(with: uuid))], sortDescriptors: [], limit: 1
        )
        do {
            guard let workout = try await descriptor.result(for: store).first else { return true }
            try await store.delete(workout)
            return true
        } catch {
            Log.app.error("Health workout delete failed: \(error)")
            return false
        }
    }

    func changes() -> AsyncStream<HealthChange> {
        guard isAvailable else { return AsyncStream { $0.finish() } }
        let (stream, continuation) = AsyncStream.makeStream(of: HealthChange.self)
        let queries = QueryBox(HealthDataKind.allCases.map { kind in
            HKObserverQuery(sampleType: Self.sampleType(of: kind), predicate: nil) { _, completion, error in
                let done = CompletionBox(completion)
                if let error {
                    // Usually "not authorized yet": nothing to read, and Health must still hear that we are done.
                    // `AppContainer.healthConnected` starts the observers again after the permission sheet.
                    Log.app.error("Health observer failed for \(String(describing: kind)): \(error)")
                    done.call()
                    return
                }
                continuation.yield(HealthChange(kind: kind) { done.call() })
            }
        })
        let store = self.store
        queries.items.forEach(store.execute)
        continuation.onTermination = { _ in queries.items.forEach(store.stop) }
        return stream
    }

    func enableBackgroundDelivery() async {
        guard isAvailable else { return }
        // A new weigh-in should appear at once; burned energy streams in all day, so hourly is enough.
        for (kind, frequency) in [(HealthDataKind.weight, HKUpdateFrequency.immediate), (.activeEnergy, .hourly)] {
            do {
                try await store.enableBackgroundDelivery(for: Self.sampleType(of: kind), frequency: frequency)
            } catch {
                Log.app.error("Health background delivery failed for \(String(describing: kind)): \(error)")
            }
        }
    }

    private static func sampleType(of kind: HealthDataKind) -> HKQuantityType {
        switch kind {
        case .weight: bodyMass
        case .activeEnergy: activeEnergy
        }
    }

    private func latestValue(of type: HKQuantityType, unit: HKUnit) async -> Double? {
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)],
            limit: 1
        )
        let sample = try? await descriptor.result(for: store).first
        return sample?.quantity.doubleValue(for: unit)
    }
}

/// The observer queries of one `changes()` stream, stopped together when it ends. HealthKit query objects are used
/// only through the thread-safe `HKHealthStore`.
private final class QueryBox: @unchecked Sendable {
    let items: [HKObserverQuery]
    init(_ items: [HKObserverQuery]) { self.items = items }
}

/// Health's "change handled" callback; calling it twice is harmless here.
private final class CompletionBox: @unchecked Sendable {
    private let lock = NSLock()
    private var completion: (() -> Void)?
    init(_ completion: @escaping () -> Void) { self.completion = completion }

    func call() {
        let pending = lock.withLock {
            defer { completion = nil }
            return completion
        }
        pending?()
    }
}
