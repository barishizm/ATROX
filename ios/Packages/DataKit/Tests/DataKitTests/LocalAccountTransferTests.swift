@testable import DataKit
import Foundation
import SwiftData
import Testing

@Suite("Local account transfer")
struct LocalAccountTransferTests {
    private let guest = UUID()

    private func seeded() async throws -> ModelContainer {
        let container = try DataStore.inMemory()
        try await TrainingFixtures.seed(container, userId: guest)
        _ = try await SwiftDataProfileRepository(modelContainer: container).upsert(DataFixtures.profileInput(), userId: guest)
        let context = ModelContext(container)
        context.insert(NutritionTarget(userId: guest, input: NutritionTargetInput(
            mode: .manual, values: NutritionTargetValues(calories: 2400, proteinG: 160, carbsG: 250, fatG: 70), activity: .moderate
        )))
        context.insert(ConsentRecord(userId: guest, kind: .terms, version: "1", granted: true))
        try context.save()
        return container
    }

    private func count(_ container: ModelContainer, _ userId: UUID) throws -> [SyncTable: Int] {
        let context = ModelContext(container)
        func rows<M: SyncableModel>(_ type: M.Type) throws -> Int { try context.fetchCount(M.syncDescriptor(.user(userId))) }
        return try Dictionary(uniqueKeysWithValues: SyncTable.allCases.map { ($0, try rows($0.modelType)) })
    }

    @Test func aNewAccountTakesOverEverything() async throws {
        let container = try await seeded()
        let before = try count(container, guest)
        #expect(before[.workouts] == 48)
        try await LocalAccountTransfer(modelContainer: container).move(from: guest, to: testUser, accountIsNew: true)
        let after = try count(container, testUser)
        #expect(after == before)
        #expect(try count(container, guest).values.allSatisfy { $0 == 0 })
        let context = ModelContext(container)
        let target = try #require(try context.fetch(NutritionTarget.syncDescriptor(.user(testUser))).first)
        #expect(target.id == NutritionTarget.id(userId: testUser) && target.calories == 2400)
        #expect(try context.fetch(FetchDescriptor<ConsentRecord>()).map(\.userId) == [testUser])
        #expect(try context.fetchCount(Workout.syncDescriptor(.state(.pending, userId: testUser))) == 48)
    }

    /// The moved rows reach the server under the account, in an order its foreign keys accept.
    @Test func theMovedRowsReachTheServer() async throws {
        let container = try await seeded()
        try await LocalAccountTransfer(modelContainer: container).move(from: guest, to: testUser, accountIsNew: true)
        let server = InMemoryRemoteStore(userId: testUser)
        let engine = SyncEngine(userId: testUser, modelContainer: container, remote: server, metadata: SyncMetadataStore())
        let report = try await engine.push()
        #expect(report.failed == 0)
        #expect(await server.rowCount(.workouts) == 48)
        #expect(await server.rowCount(.sets) == (try count(container, testUser)[.sets]))
    }

    @Test func anAccountInUseKeepsItsOwnProfileAndTarget() async throws {
        let container = try await seeded()
        try await LocalAccountTransfer(modelContainer: container).move(from: guest, to: testUser, accountIsNew: false)
        let after = try count(container, testUser)
        #expect(after[.workouts] == 48 && after[.routines] == 1)
        #expect(after[.profiles] == 0 && after[.nutritionTargets] == 0)
        #expect(try count(container, guest).values.allSatisfy { $0 == 0 })
    }

    @Test func erasingLeavesOtherRowsAlone() async throws {
        let container = try await seeded()
        let context = ModelContext(container)
        context.insert(measurement(80, on: Date(), now: Date()))
        try context.save()
        let transfer = LocalAccountTransfer(modelContainer: container)
        #expect(try await transfer.workoutCount(userId: guest) == 48)
        try await transfer.erase(userId: guest)
        #expect(try count(container, guest).values.allSatisfy { $0 == 0 })
        #expect(try count(container, testUser)[.bodyMeasurements] == 1)
    }
}
