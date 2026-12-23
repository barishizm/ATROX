@testable import DataKit
import Foundation
import SwiftData
import Testing

/// Pattern for every schema change after the first release (P099): write a store with an old schema, open it with the
/// current `DataStore`, check the user's rows survived. Add the new version to `versions` with each `SchemaVn`.
struct MigrationVersion: Sendable, CustomTestStringConvertible {
    let name: String
    let schema: any VersionedSchema.Type
    let plan: any SchemaMigrationPlan.Type
    var testDescription: String { name }
}

@Suite("Schema migration from every historical version (P099)")
struct SchemaMigrationTests {
    private enum Only1: SchemaMigrationPlan {
        static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
        static var stages: [MigrationStage] { [] }
    }
    private enum Only2: SchemaMigrationPlan {
        static var schemas: [any VersionedSchema.Type] { [SchemaV2.self] }
        static var stages: [MigrationStage] { [] }
    }
    private enum Only3: SchemaMigrationPlan {
        static var schemas: [any VersionedSchema.Type] { [SchemaV3.self] }
        static var stages: [MigrationStage] { [] }
    }
    private enum Only4: SchemaMigrationPlan {
        static var schemas: [any VersionedSchema.Type] { [SchemaV4.self] }
        static var stages: [MigrationStage] { [] }
    }
    private enum Only5: SchemaMigrationPlan {
        static var schemas: [any VersionedSchema.Type] { [SchemaV5.self] }
        static var stages: [MigrationStage] { [] }
    }
    private enum Only6: SchemaMigrationPlan {
        static var schemas: [any VersionedSchema.Type] { [SchemaV6.self] }
        static var stages: [MigrationStage] { [] }
    }

    private enum Only7: SchemaMigrationPlan {
        static var schemas: [any VersionedSchema.Type] { [SchemaV7.self] }
        static var stages: [MigrationStage] { [] }
    }

    private enum Only8: SchemaMigrationPlan {
        static var schemas: [any VersionedSchema.Type] { [SchemaV8.self] }
        static var stages: [MigrationStage] { [] }
    }

    private enum Only9: SchemaMigrationPlan {
        static var schemas: [any VersionedSchema.Type] { [SchemaV9.self] }
        static var stages: [MigrationStage] { [] }
    }

    private enum Only10: SchemaMigrationPlan {
        static var schemas: [any VersionedSchema.Type] { [SchemaV10.self] }
        static var stages: [MigrationStage] { [] }
    }

    private enum Only11: SchemaMigrationPlan {
        static var schemas: [any VersionedSchema.Type] { [SchemaV11.self] }
        static var stages: [MigrationStage] { [] }
    }

    private enum Only12: SchemaMigrationPlan {
        static var schemas: [any VersionedSchema.Type] { [SchemaV12.self] }
        static var stages: [MigrationStage] { [] }
    }

    private static let versions: [MigrationVersion] = [
        MigrationVersion(name: "V1", schema: SchemaV1.self, plan: Only1.self),
        MigrationVersion(name: "V2", schema: SchemaV2.self, plan: Only2.self),
        MigrationVersion(name: "V3", schema: SchemaV3.self, plan: Only3.self),
        MigrationVersion(name: "V4", schema: SchemaV4.self, plan: Only4.self),
        MigrationVersion(name: "V5", schema: SchemaV5.self, plan: Only5.self),
        MigrationVersion(name: "V6", schema: SchemaV6.self, plan: Only6.self),
        MigrationVersion(name: "V7", schema: SchemaV7.self, plan: Only7.self),
        MigrationVersion(name: "V8", schema: SchemaV8.self, plan: Only8.self),
        MigrationVersion(name: "V9", schema: SchemaV9.self, plan: Only9.self),
        MigrationVersion(name: "V10", schema: SchemaV10.self, plan: Only10.self),
        MigrationVersion(name: "V11", schema: SchemaV11.self, plan: Only11.self),
        MigrationVersion(name: "V12", schema: SchemaV12.self, plan: Only12.self),
    ]

    @Test func everyHistoricalVersionIsCoveredByThePlan() {
        #expect(DataMigrationPlan.schemas.count == Self.versions.count + 1)
        #expect(Self.versions.count == 12, "the number of cases below")
    }

    /// Every version in a process of its own, as on a phone. SwiftData finds a class by the name of its entity, for the whole
    /// process: a test beside this one that uses the current `BodyMeasurement` could take the place of the old class.
    @Test(arguments: 0..<12)
    func oldStoreOpensWithTheCurrentSchemaAndKeepsUserData(index: Int) async {
        await #expect(processExitsWith: .success) { [index] in
            try SchemaMigrationTests.writeWithTheOldSchemaAndOpen(SchemaMigrationTests.versions[index])
        }
    }

    private static func writeWithTheOldSchemaAndOpen(_ version: MigrationVersion) throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let folder = dir.appendingPathComponent("Library/Application Support", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let rowId: UUID
        do {
            let schema = Schema(versionedSchema: version.schema)
            let config = ModelConfiguration(schema: schema, url: folder.appendingPathComponent("ATROX.store"))
            let old = try ModelContainer(for: schema, migrationPlan: version.plan, configurations: config)
            let context = ModelContext(old)
            let day = Date(timeIntervalSince1970: 1_700_000_000)
            let weighIn = MeasurementInput(date: day, weightKg: 82.5)
            // The `BodyMeasurement` class changed with V11.
            if ["V11", "V12"].contains(version.name) {
                let row = SchemaV11.BodyMeasurement(userId: testUser, input: weighIn, now: day)
                rowId = row.id
                context.insert(row)
            } else {
                let row = SchemaV1.BodyMeasurement(userId: testUser, input: weighIn, now: day)
                rowId = row.id
                context.insert(row)
            }
            try context.save()
        }

        let current = try DataStore.onDisk(directory: dir)
        let rows = try ModelContext(current).fetch(FetchDescriptor<BodyMeasurement>())
        #expect(rows.count == 1)
        #expect(rows.first?.id == rowId)
        #expect(rows.first?.weightKg == 82.5)
        #expect(rows.first?.circumferences.isEmpty == true)
    }

    /// A store file written with V11, opened by the current app: V12 gave `UserProfile` two answers that did not exist yet, V13
    /// gave `SetEntry` a time.
    /// In a process of its own, as on a phone: the other tests here use the old classes of the same entities.
    @Test func aProfileAndASetFromAnOldStoreAreKept() async {
        await #expect(processExitsWith: .success) {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: dir) }
            let folder = dir.appendingPathComponent("Library/Application Support", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = try #require(Bundle.module.url(forResource: "v11", withExtension: "store", subdirectory: "Fixtures"))
            try FileManager.default.copyItem(at: file, to: folder.appendingPathComponent("ATROX.store"))

            let context = ModelContext(try DataStore.onDisk(directory: dir))
            let profile = try #require(try context.fetch(FetchDescriptor<UserProfile>()).first)
            #expect(profile.id == UUID(uuidString: "00000000-0000-4000-8000-0000000000B1"))
            #expect(profile.firstName == "Ada" && profile.heightCm == 171.5 && profile.weeklyFrequency == 4)
            #expect(profile.limitations == ["knee", "note:left side"])
            #expect(profile.focusMuscles.isEmpty && profile.trainingDays.isEmpty, "never asked")
            #expect(try context.fetch(FetchDescriptor<BodyMeasurement>()).first?.weightKg == 82.5)
            let set = try #require(try context.fetch(FetchDescriptor<SetEntry>()).first)
            #expect(set.id == UUID(uuidString: "00000000-0000-4000-8000-0000000000D1"))
            #expect(set.weightKg == 82.5 && set.reps == 8 && set.rir == 2 && set.isCompleted && set.syncState == .pending)
            #expect(set.durationSeconds == nil, "a set of repetitions")
        }
    }
}
