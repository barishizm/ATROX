import DataKit
import Foundation
import Testing

@testable import ATROX

/// Apple Health integration (P023), against the fake `HealthService`.
@MainActor
struct HealthTests {
    private static let calendar = Calendar(identifier: .gregorian)
    private static let today = Date(timeIntervalSince1970: 1_800_000_000)

    private static func day(_ offset: Int, hour: Int = 8) -> Date {
        let start = calendar.startOfDay(for: today)
        let shifted = calendar.date(byAdding: .day, value: offset, to: start) ?? start
        return calendar.date(byAdding: .hour, value: hour, to: shifted) ?? shifted
    }

    private static func sample(_ offset: Int, _ weight: Double, hour: Int = 8, own: Bool = false) -> HealthWeightSample {
        HealthWeightSample(date: day(offset, hour: hour), weightKg: weight, isFromThisApp: own)
    }

    private static func snapshot(_ offset: Int, _ weight: Double) -> MeasurementSnapshot {
        MeasurementSnapshot(userId: UUID(), input: MeasurementInput(date: day(offset), weightKg: weight))
    }

    private static func connection() -> HealthConnection {
        HealthConnection(defaults: UserDefaults(suiteName: "HealthTests-\(UUID())")!)
    }

    private static func adds(_ actions: [HealthImport.Action]) -> [Double] {
        actions.compactMap { if case .add(let input) = $0 { input.weightKg } else { nil } }
    }

    // MARK: Import rules

    @Test func importsOnlyNewReadingsOldestFirstAsHealthKit() {
        let actions = HealthImport.plan(
            samples: [Self.sample(-1, 80), Self.sample(-3, 81)], existing: [], seen: [], calendar: Self.calendar
        )
        #expect(Self.adds(actions) == [81, 80])
        #expect(actions.allSatisfy { if case .add(let input) = $0 { input.source == .healthkit } else { false } })
    }

    @Test func skipsAReadingThatMatchesAnExistingMeasurementOfThatDay() {
        let actions = HealthImport.plan(
            samples: [Self.sample(-1, 80.02), Self.sample(-2, 79)], existing: [Self.snapshot(-1, 80)], seen: [],
            calendar: Self.calendar
        )
        #expect(actions.count == 1)
        #expect(Self.adds(actions) == [79])
    }

    @Test func aLaterDifferentWeightOnTheSameDayUpdatesThatDaysWeighIn() {
        let local = MeasurementSnapshot(
            userId: UUID(), input: MeasurementInput(date: Self.day(-1, hour: 7), weightKg: 80, bodyFatPct: 18)
        )
        let actions = HealthImport.plan(samples: [Self.sample(-1, 82, hour: 9)], existing: [local], seen: [], calendar: Self.calendar)
        guard case .update(let id, let input) = actions.first else { Issue.record("expected an update"); return }
        #expect(id == local.id)
        #expect(input.weightKg == 82)
        #expect(input.bodyFatPct == 18)  // what Health does not know stays
        #expect(input.source == .healthkit)
    }

    @Test func anEarlierHealthReadingDoesNotOverrideALaterLocalWeighIn() {
        let actions = HealthImport.plan(
            samples: [Self.sample(-1, 82, hour: 6)], existing: [Self.snapshot(-1, 80)], seen: [], calendar: Self.calendar
        )
        #expect(actions.isEmpty)
    }

    @Test func keepsOnlyTheLatestReadingOfEachDay() {
        let actions = HealthImport.plan(
            samples: [Self.sample(-1, 80, hour: 7), Self.sample(-1, 79, hour: 21), Self.sample(-1, 81, hour: 12)],
            existing: [], seen: [], calendar: Self.calendar
        )
        #expect(Self.adds(actions) == [79])
    }

    @Test func neverImportsWhatThisAppWroteImplausibleWeightsOrSeenReadings() {
        let seen = Self.sample(-4, 78)
        let actions = HealthImport.plan(
            samples: [Self.sample(-1, 80, own: true), Self.sample(-2, 5), Self.sample(-3, 900), seen],
            existing: [], seen: [seen.id], calendar: Self.calendar
        )
        #expect(actions.isEmpty)
    }

    @Test func readsAYearBackTheFirstTimeAndNinetyDaysAfter() {
        #expect(HealthImport.startDate(firstImport: true, now: Self.today, calendar: Self.calendar)
            == Self.calendar.startOfDay(for: Self.calendar.date(byAdding: .year, value: -1, to: Self.today)!))
        #expect(HealthImport.startDate(firstImport: false, now: Self.today, calendar: Self.calendar) == Self.day(-90, hour: 0))
    }

    // MARK: Automatic import

    private struct ImportEnv {
        let importer: HealthAutoImporter
        let repository: SwiftDataMeasurementRepository
        let connection: HealthConnection
        let userId: UUID
        let changes: ChangeLog
    }

    /// What the importer reported, in order.
    private actor ChangeLog {
        private(set) var kinds: [HealthDataKind] = []
        func append(_ kind: HealthDataKind) { kinds.append(kind) }
    }

    private static func importEnv(health: FakeHealthService, connected: Bool = true) throws -> ImportEnv {
        let repository = SwiftDataMeasurementRepository(modelContainer: try DataStore.inMemory())
        let connection = Self.connection()
        let userId = UUID()
        if connected { connection.markConnected(userId: userId) }
        let changes = ChangeLog()
        let today = Self.today
        let importer = HealthAutoImporter(
            health: health, connection: connection, measurements: { repository }, currentUser: { userId },
            now: { today }, calendar: Self.calendar, onChange: { await changes.append($0) }
        )
        return ImportEnv(importer: importer, repository: repository, connection: connection, userId: userId, changes: changes)
    }

    @Test func nothingIsImportedBeforeTheUserConnectsHealth() async throws {
        let env = try Self.importEnv(health: FakeHealthService(samples: [Self.sample(-1, 80)]), connected: false)
        await env.importer.importWeights()
        #expect(try await env.repository.all(userId: env.userId).isEmpty)
        #expect(await env.changes.kinds.isEmpty)
    }

    @Test func importsOnceConnectedAndIsIdempotent() async throws {
        let env = try Self.importEnv(health: FakeHealthService(samples: [Self.sample(-1, 80), Self.sample(-2, 81)]))
        await env.importer.importWeights()
        let first = try await env.repository.all(userId: env.userId)
        #expect(first.map(\.input.weightKg) == [80, 81])
        #expect(first.allSatisfy { $0.input.source == .healthkit })
        await env.importer.importWeights()
        #expect(try await env.repository.all(userId: env.userId).count == 2)
        #expect(await env.changes.kinds == [.weight])  // the second run found nothing and said nothing
    }

    @Test func aReadingEnteredInHealthArrivesWithoutAButtonPress() async throws {
        let health = FakeHealthService()
        let env = try Self.importEnv(health: health)
        let listening = Task { await env.importer.listen() }
        defer { listening.cancel() }
        try await Self.waitUntilListening(health)
        await health.receive(Self.sample(-1, 79.5))
        var waited = 0
        while try await env.repository.all(userId: env.userId).isEmpty, waited < 200 {
            try await Task.sleep(for: .milliseconds(10))
            waited += 1
        }
        #expect(try await env.repository.all(userId: env.userId).map(\.input.weightKg) == [79.5])
    }

    @Test func overlappingRunsSaveAReadingOnce() async throws {
        let env = try Self.importEnv(health: FakeHealthService(samples: [Self.sample(-1, 80)]))
        async let first: Void = env.importer.importWeights()
        async let second: Void = env.importer.importWeights()
        async let third: Void = env.importer.importWeights()
        _ = await (first, second, third)
        await env.importer.importWeights()
        #expect(try await env.repository.all(userId: env.userId).count == 1)
    }

    @Test func aWeighInDeletedHereDoesNotComeBack() async throws {
        let env = try Self.importEnv(health: FakeHealthService(samples: [Self.sample(-1, 80)]))
        await env.importer.importWeights()
        let imported = try #require(try await env.repository.all(userId: env.userId).first)
        try await env.repository.delete(id: imported.id)
        await env.importer.importWeights()
        #expect(try await env.repository.all(userId: env.userId).isEmpty)
    }

    @Test func aBackdatedReadingIsStillImported() async throws {
        let health = FakeHealthService(samples: [Self.sample(-1, 80)])
        let env = try Self.importEnv(health: health)
        await env.importer.importWeights()
        await health.receive(Self.sample(-20, 83))  // typed into Health for three weeks ago
        await env.importer.importWeights()
        #expect(try await env.repository.all(userId: env.userId).map(\.input.weightKg) == [80, 83])
    }

    /// Changes are delivered only to a running `changes()` stream, as with Health's observer queries.
    private static func waitUntilListening(_ health: FakeHealthService, count: Int = 1) async throws {
        var waited = 0
        while health.listenerCount != count, waited < 200 {
            try await Task.sleep(for: .milliseconds(5))
            waited += 1
        }
        #expect(health.listenerCount == count)
    }

    @Test func listeningAgainReplacesTheEarlierObserversAndStillImports() async throws {
        let health = FakeHealthService()
        let env = try Self.importEnv(health: health)
        let first = Task { await env.importer.listen() }
        try await Self.waitUntilListening(health)
        first.cancel()  // what `AppContainer.healthConnected` does before listening again
        try await Self.waitUntilListening(health, count: 0)
        let second = Task { await env.importer.listen() }
        defer { second.cancel() }
        try await Self.waitUntilListening(health)
        await health.receive(Self.sample(-1, 78))
        var waited = 0
        while try await env.repository.all(userId: env.userId).isEmpty, waited < 200 {
            try await Task.sleep(for: .milliseconds(10))
            waited += 1
        }
        #expect(try await env.repository.all(userId: env.userId).map(\.input.weightKg) == [78])
    }

    @Test func burnedEnergyChangesAreReportedOnlyWhenConnected() async throws {
        let health = FakeHealthService()
        let env = try Self.importEnv(health: health, connected: false)
        let listening = Task { await env.importer.listen() }
        defer { listening.cancel() }
        try await Self.waitUntilListening(health)
        let handled = AsyncStream.makeStream(of: Void.self)
        var iterator = handled.stream.makeAsyncIterator()
        health.emit(.activeEnergy) { handled.continuation.yield() }
        _ = await iterator.next()  // Health heard back even though nothing was reported
        #expect(await env.changes.kinds.isEmpty)
        env.connection.markConnected(userId: env.userId)
        health.emit(.activeEnergy) { handled.continuation.yield() }
        _ = await iterator.next()
        #expect(await env.changes.kinds == [.activeEnergy])
    }

    // MARK: Profile screen

    @Test func connectingAsksOnceThenImportsWithoutFurtherPresses() async throws {
        let health = FakeHealthService(samples: [Self.sample(-1, 80)])
        let connection = Self.connection()
        let env = try await ProfileModelTests.makeHarness(health: health, healthConnection: connection)
        await env.model.load()
        #expect(!env.model.isHealthConnected)
        let calls = CallCounter()
        env.model.onHealthConnected = { calls.count += 1 }
        await env.model.connectHealth()
        #expect(env.model.isHealthConnected)
        #expect(connection.isConnected(userId: env.userId))
        #expect(calls.count == 1)
        #expect(await health.authorizationRequests == 1)
    }

    @Test func newMeasurementIsWrittenToHealthAndNotImportedBack() async throws {
        let health = FakeHealthService()
        let env = try await ProfileModelTests.makeHarness(health: health)
        await env.model.load()
        #expect(await env.model.addMeasurement(weightKg: 77.5, date: Self.today))
        #expect(await health.saved.map(\.weightKg) == [77.5])
        // What we wrote comes back from Health as ours and must not be imported again.
        let actions = HealthImport.plan(
            samples: await health.weightSamples(since: .distantPast), existing: env.model.measurements, seen: [],
            calendar: Self.calendar
        )
        #expect(actions.isEmpty)
    }

    @Test func deniedOrMissingHealthFallsBackToManualEntry() async throws {
        let denied = FakeHealthService(authorizationGranted: false, samples: [Self.sample(-1, 80)])
        let env = try await ProfileModelTests.makeHarness(health: denied)
        await env.model.load()
        #expect(await env.model.addMeasurement(weightKg: 70, date: Self.today))  // local save still works
        #expect(await denied.saved.isEmpty)

        let absent = try await ProfileModelTests.makeHarness()
        #expect(!absent.model.isHealthAvailable)
        await absent.model.connectHealth()
        #expect(!absent.model.isHealthConnected)  // nothing happened
    }

    // MARK: Onboarding

    @Test func suggestionWaitsForTheUsersYesAndThenFillsTheDraft() async throws {
        let profile = HealthBodyProfile(
            heightCm: 181.6, weightKg: 82.3, birthDate: OnboardingViewModelTests.date(1993, 4, 5), sex: .male
        )
        let health = FakeHealthService(profile: profile)
        let env = try OnboardingViewModelTests.harness(health: health)
        await env.model.requestHealthSuggestion()
        #expect(await health.authorizationRequests == 1)
        #expect(env.model.healthSuggestion?.heightCm == 182)  // wheel steps: 1 cm
        #expect(env.model.healthSuggestion?.weightKg == 82.5)  // wheel steps: 0.5 kg
        #expect(env.model.draft.heightCm == OnboardingRules.defaultHeightCm)  // not applied yet
        env.model.applyHealthSuggestion()
        #expect(env.model.draft.heightCm == 182)
        #expect(env.model.draft.weightKg == 82.5)
        #expect(env.model.draft.sex == .male)
        #expect(env.model.draft.birthDate == OnboardingViewModelTests.date(1993, 4, 5))
        #expect(env.model.healthSuggestion == nil)
    }

    /// "I'd rather not say" was the answer; what Health knows does not replace it.
    @Test func healthDoesNotOverruleAnOpenSex() async throws {
        let health = FakeHealthService(profile: HealthBodyProfile(heightCm: 181, sex: .male))
        let env = try OnboardingViewModelTests.harness(health: health)
        env.model.setSex(.unspecified)
        await env.model.requestHealthSuggestion()
        env.model.applyHealthSuggestion()
        #expect(env.model.draft.heightCm == 181 && env.model.draft.sex == .unspecified)
    }

    @Test func decliningTheSuggestionChangesNothing() async throws {
        let health = FakeHealthService(profile: HealthBodyProfile(heightCm: 190, weightKg: 90))
        let env = try OnboardingViewModelTests.harness(health: health)
        await env.model.requestHealthSuggestion()
        env.model.dismissHealthSuggestion()
        env.model.applyHealthSuggestion()  // nothing pending any more
        #expect(env.model.draft.heightCm == OnboardingRules.defaultHeightCm)
        #expect(env.model.draft.weightKg == OnboardingRules.defaultWeightKg)
    }

    @Test func unusableHealthValuesAreDroppedAndEmptyHealthIsReported() async throws {
        let under16 = OnboardingViewModelTests.date(2015, 1, 1)
        let junk = HealthBodyProfile(heightCm: 20, weightKg: 900, birthDate: under16, sex: nil)
        let env = try OnboardingViewModelTests.harness(health: FakeHealthService(profile: junk))
        await env.model.requestHealthSuggestion()
        #expect(env.model.healthSuggestion == nil)
        #expect(env.model.healthFoundNothing)

        let denied = try OnboardingViewModelTests.harness(health: FakeHealthService(authorizationGranted: false))
        await denied.model.requestHealthSuggestion()
        #expect(denied.model.healthSuggestion == nil)
        #expect(denied.model.healthFoundNothing)
        #expect(!(try OnboardingViewModelTests.harness()).model.isHealthAvailable)
    }
}

@MainActor
private final class CallCounter {
    var count = 0
}
