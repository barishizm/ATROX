import DataKit
import Foundation
import SwiftData
import Testing

@testable import ATROX

struct LocalStoreTests {
    @Test func appGroupIDDerivesFromBundleID() throws {
        let group = try #require(Bundle.main.infoDictionary?["AppGroupID"] as? String)
        #expect(group.hasPrefix("group.com.barishizm.atrox"))
    }

    @Test func appGroupContainerOpensAndPersists() async throws {
        let group = try #require(Bundle.main.infoDictionary?["AppGroupID"] as? String)
        // Simulator builds carry the app-group entitlement, so the shared container must resolve.
        // A folder of its own inside the group: the installed app keeps its live store next to it, and a row written
        // there would be taken for another account's data on the next launch.
        let shared = try #require(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group))
        let folder = shared.appendingPathComponent("UnitTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let container = try DataStore.production(appGroupID: group, resolveContainer: { _ in folder })
        let userId = UUID()
        let repo = SwiftDataProfileRepository(modelContainer: container)
        try await repo.upsert(DataFixtures.profileInput(), userId: userId)
        #expect(try await repo.profile(userId: userId) != nil)
        try await repo.delete(userId: userId)
    }
}

/// What the app does when its store does not open.
struct LocalStoreOpeningTests {
    private struct Broken: Error {}

    @Test func aStoreThatDoesNotOpenIsNeverReplacedByAnEmptyOne() {
        var openedSandbox = false
        let store = LocalStore.open(appGroupID: "group", production: { _ in throw Broken() }, sandbox: {
            openedSandbox = true
            return try DataStore.inMemory()
        })
        #expect(store == nil)
        #expect(!openedSandbox)
    }

    @Test func aBuildWithoutAnAppGroupUsesItsSandbox() throws {
        let sandbox = try DataStore.inMemory()
        let missingGroup = LocalStore.open(
            appGroupID: "group", production: { throw DataStore.StoreError.appGroupUnavailable($0) }, sandbox: { sandbox }
        )
        let missingKey = LocalStore.open(appGroupID: nil, production: { _ in throw Broken() }, sandbox: { sandbox })
        #expect(missingGroup === sandbox)
        #expect(missingKey === sandbox)
    }

    @Test func aSandboxThatDoesNotOpenIsReportedToo() {
        #expect(LocalStore.open(appGroupID: nil, sandbox: { throw Broken() }) == nil)
    }
}
