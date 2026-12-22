import Foundation
import SwiftData

/// Hands what was logged without an account over to the account the person then signs in to.
///
/// Row ids stay the same, so nothing that points at a row breaks; every row becomes pending and goes up with the next
/// sync. All of it happens in one save: after a crash the rows belong either to one user or to the other.
public struct LocalAccountTransfer: Sendable {
    private let modelContainer: ModelContainer
    private let clock: @Sendable () -> Date

    public init(modelContainer: ModelContainer, clock: @escaping @Sendable () -> Date = { Date() }) {
        self.modelContainer = modelContainer
        self.clock = clock
    }

    /// - Parameter accountIsNew: the account was just created. An account that has been used before keeps its own
    ///   profile, settings and food target; only one row of each can exist and those were set up first.
    public func move(from guest: UUID, to user: UUID, accountIsNew: Bool) async throws {
        guard guest != user else { return }
        try await Worker(modelContainer: modelContainer).move(from: guest, to: user, accountIsNew: accountIsNew, now: clock())
    }

    /// Finished workouts logged under `userId`, to tell the person what is about to move.
    public func workoutCount(userId: UUID) async throws -> Int {
        try await Worker(modelContainer: modelContainer).workoutCount(userId: userId)
    }

    /// Deletes every row of `userId` from the device.
    public func erase(userId: UUID) async throws {
        try await Worker(modelContainer: modelContainer).erase(userId: userId)
    }

    @ModelActor
    fileprivate actor Worker {
        /// One row per user on the server.
        private static let single: Set<SyncTable> = [.profiles, .userSettings, .nutritionTargets]
        /// Worked out from the workouts, with ids made from the user's id: dropped here and calculated again.
        private static let derived: Set<SyncTable> = [.scoreSnapshots, .insights]

        func move(from guest: UUID, to user: UUID, accountIsNew: Bool, now: Date) throws {
            for table in SyncTable.allCases {
                if Self.derived.contains(table) || (Self.single.contains(table) && !accountIsNew) {
                    try delete(table.modelType, userId: guest)
                } else if table == .nutritionTargets {
                    try moveTarget(from: guest, to: user, now: now)
                } else {
                    try rekey(table.modelType, from: guest, to: user, now: now)
                }
            }
            for consent in try modelContext.fetch(FetchDescriptor<ConsentRecord>(predicate: #Predicate { $0.userId == guest })) {
                consent.userId = user
                consent.syncState = .pending
            }
            try modelContext.save()
        }

        func erase(userId: UUID) throws {
            for table in SyncTable.allCases { try delete(table.modelType, userId: userId) }
            for consent in try modelContext.fetch(FetchDescriptor<ConsentRecord>(predicate: #Predicate { $0.userId == userId })) {
                modelContext.delete(consent)
            }
            try modelContext.save()
        }

        func workoutCount(userId: UUID) throws -> Int {
            try modelContext.fetchCount(FetchDescriptor<Workout>(predicate: #Predicate {
                $0.userId == userId && $0.deletedAt == nil && $0.endedAt != nil
            }))
        }

        private func rekey<M: SyncableModel>(_ type: M.Type, from guest: UUID, to user: UUID, now: Date) throws {
            for row in try modelContext.fetch(M.syncDescriptor(.user(guest))) {
                row.userId = user
                row.markPending(at: now)
            }
        }

        /// The target's id is made from the user's id, so the row is written anew.
        private func moveTarget(from guest: UUID, to user: UUID, now: Date) throws {
            for row in try modelContext.fetch(NutritionTarget.syncDescriptor(.user(guest))) {
                if row.deletedAt == nil { modelContext.insert(NutritionTarget(userId: user, input: row.input, now: now)) }
                modelContext.delete(row)
            }
        }

        private func delete<M: SyncableModel>(_ type: M.Type, userId: UUID) throws {
            for row in try modelContext.fetch(M.syncDescriptor(.user(userId))) { modelContext.delete(row) }
        }
    }
}
