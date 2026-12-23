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
    /// - Returns: exercises whose records have to be worked out again once the account's own workouts are here too. Two
    ///   sets of records cannot simply be put together: only one of them holds.
    @discardableResult
    public func move(from guest: UUID, to user: UUID, accountIsNew: Bool) async throws -> Set<ExerciseRef> {
        guard guest != user else { return [] }
        return try await Worker(modelContainer: modelContainer).move(from: guest, to: user, accountIsNew: accountIsNew, now: clock())
    }

    /// Exercises `userId` holds records in. Noted before a move: were the app closed in the middle of it, nobody would know
    /// afterwards which records to work out again.
    public func recordedExercises(userId: UUID) async throws -> Set<ExerciseRef> {
        try await Worker(modelContainer: modelContainer).recordedExercises(userId: userId)
    }

    /// What someone logged here.
    public struct Contents: Sendable, Equatable {
        public var workouts: Int
        /// Programs, food, exercises or weigh-ins; the one weigh-in of the first questions does not count.
        public var hasOther: Bool
        public var isEmpty: Bool { workouts == 0 && !hasOther }
    }

    /// What is logged under `userId`, to tell the person what is about to move.
    public func contents(userId: UUID) async throws -> Contents {
        try await Worker(modelContainer: modelContainer).contents(userId: userId)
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

        func move(from guest: UUID, to user: UUID, accountIsNew: Bool, now: Date) throws -> Set<ExerciseRef> {
            let stale = accountIsNew ? [] : try recordedExercises(userId: guest)
            if !accountIsNew { try dropPersonal(of: guest) }
            for table in SyncTable.allCases {
                if table == .personalRecords, !accountIsNew {
                    try delete(table.modelType, userId: guest)
                } else if Self.derived.contains(table) || (Self.single.contains(table) && !accountIsNew) {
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
            return stale
        }

        func recordedExercises(userId: UUID) throws -> Set<ExerciseRef> {
            Set(try modelContext.fetch(PersonalRecord.syncDescriptor(.user(userId))).filter { $0.deletedAt == nil }
                .compactMap { ExerciseRef(exerciseId: $0.exerciseId, customExerciseId: $0.customExerciseId) })
        }

        func erase(userId: UUID) throws {
            for table in SyncTable.allCases { try delete(table.modelType, userId: userId) }
            for consent in try modelContext.fetch(FetchDescriptor<ConsentRecord>(predicate: #Predicate { $0.userId == userId })) {
                modelContext.delete(consent)
            }
            try modelContext.save()
        }

        func contents(userId: UUID) throws -> Contents {
            // Sets told in the first questions are an answer, not something that was logged.
            let told = WorkoutSource.onboarding.rawValue
            let logged = try modelContext.fetch(FetchDescriptor<Workout>(predicate: #Predicate {
                $0.userId == userId && $0.deletedAt == nil && $0.sourceRaw != told
            }))
            let workouts = logged.count { $0.endedAt != nil }
            let others: [SyncTable] = [.routines, .customExercises, .foodEntries, .diaryLogs]
            let hasOther = try logged.count > workouts || others.contains { try live($0.modelType, userId: userId) > 0 }
                || live(BodyMeasurement.self, userId: userId) > 1
            return Contents(workouts: workouts, hasOther: hasOther)
        }

        private func live<M: SyncableModel>(_ type: M.Type, userId: UUID) throws -> Int {
            try modelContext.fetch(M.syncDescriptor(.user(userId))).count { $0.deletedAt == nil }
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

        /// An account in use has its own weight plan and its own first sets: the guest's would replace the one and pass for
        /// "last time" in the other.
        private func dropPersonal(of guest: UUID) throws {
            let goal = DiaryLogKind.goalWeight.rawValue
            for row in try modelContext.fetch(FetchDescriptor<DiaryLog>(predicate: #Predicate { $0.userId == guest && $0.kindRaw == goal })) {
                modelContext.delete(row)
            }
            let told = WorkoutSource.onboarding.rawValue
            let workouts = try modelContext.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.userId == guest && $0.sourceRaw == told }))
            let workoutIds = workouts.map(\.id)
            let exercises = try modelContext.fetch(FetchDescriptor<WorkoutExercise>(predicate: #Predicate { workoutIds.contains($0.workoutId) }))
            let exerciseIds = exercises.map(\.id)
            for set in try modelContext.fetch(FetchDescriptor<SetEntry>(predicate: #Predicate { exerciseIds.contains($0.workoutExerciseId) })) {
                modelContext.delete(set)
            }
            exercises.forEach(modelContext.delete)
            workouts.forEach(modelContext.delete)
        }

        private func delete<M: SyncableModel>(_ type: M.Type, userId: UUID) throws {
            for row in try modelContext.fetch(M.syncDescriptor(.user(userId))) { modelContext.delete(row) }
        }
    }
}
