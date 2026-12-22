import Foundation
import SwiftData

/// What to do with an exercise name of the file.
public enum ImportChoice: Sendable, Equatable {
    case catalog(String)
    /// One of the user's own exercises that exists already.
    case existing(UUID)
    /// An exercise of the user's own with this name; `muscle` is its main muscle.
    case own(muscle: String)
    case leaveOut
}

/// One finished import; enough to take it back.
public struct ImportReceipt: Sendable, Equatable, Codable {
    public var date: Date
    public var workoutIds: [UUID]
    public var customExerciseIds: [UUID]
    /// Workouts that were here already and were not added again.
    public var alreadyHere: Int

    public init(date: Date, workoutIds: [UUID], customExerciseIds: [UUID], alreadyHere: Int) {
        self.date = date
        self.workoutIds = workoutIds
        self.customExerciseIds = customExerciseIds
        self.alreadyHere = alreadyHere
    }
}

/// Writes training read from another app into the store and rebuilds the records it changes.
public struct WorkoutImporter: Sendable {
    private let modelContainer: ModelContainer
    private let records: any PersonalRecordDetecting
    private let clock: @Sendable () -> Date

    public init(modelContainer: ModelContainer, records: any PersonalRecordDetecting, clock: @escaping @Sendable () -> Date = { Date() }) {
        self.modelContainer = modelContainer
        self.records = records
        self.clock = clock
    }

    /// Everything goes in with one save, so an interrupted import leaves nothing behind. A workout that starts within a
    /// minute of one already here is taken for the same one.
    ///
    /// - Parameter halved: names whose weights in the file are both sides together, while the exercise counts one side.
    public func run(
        _ history: ImportedHistory, choices: [String: ImportChoice], halved: Set<String> = [], userId: UUID
    ) async throws -> ImportReceipt {
        precondition(!history.needsUnit, "ask for the unit first")
        let writer = Writer(modelContainer: modelContainer)
        let outcome = try await writer.write(history, choices: choices, halved: halved, userId: userId, now: clock())
        await rebuildRecords(outcome.refs, userId: userId)
        return outcome.receipt
    }

    /// The workouts are in the store by now. A record that cannot be worked out is made again with the next set of that
    /// exercise; it must not make a finished import look like a failed one.
    private func rebuildRecords(_ refs: Set<ExerciseRef>, userId: UUID) async {
        for ref in refs {
            do { try await records.exerciseChanged(ref: ref, userId: userId) } catch {
                Log.data.error("Records after an import: \(String(describing: error), privacy: .public)")
            }
        }
    }

    /// Positions of the file's workouts that are here already.
    public func alreadyHere(_ history: ImportedHistory, userId: UUID) async throws -> Set<Int> {
        try await Writer(modelContainer: modelContainer).duplicates(history, userId: userId)
    }

    /// Takes an import back. Workouts edited since go too; exercises made for it stay when something else uses them.
    public func undo(_ receipt: ImportReceipt, userId: UUID) async throws {
        await rebuildRecords(try await Writer(modelContainer: modelContainer).remove(receipt, userId: userId, now: clock()), userId: userId)
    }
}

@ModelActor
private actor Writer {
    struct Outcome: Sendable {
        let receipt: ImportReceipt
        let refs: Set<ExerciseRef>
    }

    func duplicates(_ history: ImportedHistory, userId: UUID) throws -> Set<Int> {
        let here = try modelContext.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil }))
        let starts = here.map(\.startedAt).sorted()
        let same = Set(history.workouts.indices.filter { index in
            let start = history.workouts[index].start
            // First existing start that is not more than a minute earlier.
            var low = 0, high = starts.count
            while low < high {
                let middle = (low + high) / 2
                if starts[middle] < start.addingTimeInterval(-60) { low = middle + 1 } else { high = middle }
            }
            return low < starts.count && starts[low] <= start.addingTimeInterval(60)
        })
        return same.union(shifted(history, except: same, here: here))
    }

    /// The files carry no time zone, so one read again in another country has every start moved by the same hours. It is
    /// the same training when workouts with the same name and length are all (give or take an hour of summer time) that
    /// far apart. Lengths are compared in minutes: exports round them.
    private func shifted(_ history: ImportedHistory, except found: Set<Int>, here: [Workout]) -> Set<Int> {
        struct Shape: Hashable { let name: String?; let minutes: Int }
        func shape(_ name: String?, _ start: Date, _ end: Date) -> Shape { Shape(name: name, minutes: Int((end.timeIntervalSince(start) / 60).rounded())) }
        // What was recognised already is spoken for on both sides.
        let taken = found.map { history.workouts[$0].start }.sorted()
        let open = here.filter { row in !taken.contains { abs($0.timeIntervalSince(row.startedAt)) <= 60 } }
        let known = Dictionary(grouping: open) { shape($0.name, $0.startedAt, $0.endedAt ?? $0.startedAt) }.mapValues { $0.map(\.startedAt) }
        var byShift: [Int: Set<Int>] = [:]
        for (index, workout) in history.workouts.enumerated() where !found.contains(index) {
            for start in known[shape(workout.name, workout.start, workout.end)] ?? [] {
                let quarters = workout.start.timeIntervalSince(start) / 900
                // No two places where people train are a whole day apart, but two days of a routine are.
                guard abs(quarters) <= 22 * 4, abs(quarters) > 0.5, abs(quarters - quarters.rounded()) < 0.07 else { continue }
                byShift[Int(quarters.rounded()), default: []].insert(index)
            }
        }
        let candidates = byShift.keys.map { shift in (shift, [shift - 4, shift, shift + 4].reduce(into: Set<Int>()) { $0.formUnion(byShift[$1] ?? []) }) }
        guard let best = candidates.max(by: { ($0.1.count, byShift[$0.0]?.count ?? 0, -abs($0.0)) < ($1.1.count, byShift[$1.0]?.count ?? 0, -abs($1.0)) })?.1
        else { return [] }
        // One or two alike can be chance, unless they are the whole file.
        return best.count >= 3 || best.count == history.workouts.count ? best : []
    }

    func write(_ history: ImportedHistory, choices: [String: ImportChoice], halved: Set<String>, userId: UUID, now: Date) throws -> Outcome {
        let known = try duplicates(history, userId: userId)
        var refs: [String: ExerciseRef] = [:]
        var made: [UUID] = []
        for (name, choice) in choices.sorted(by: { $0.key < $1.key }) {
            switch choice {
            case .catalog(let id): refs[name] = .catalog(id)
            case .existing(let id): refs[name] = .custom(id)
            case .own(let muscle):
                if let existing = try ownExercise(named: name, userId: userId) { refs[name] = .custom(existing); continue }
                let input = try CustomExerciseInput(name: String(name.prefix(ExerciseVocabulary.nameLimit)), primaryMuscles: [muscle]).validated()
                let exercise = CustomExercise(userId: userId, input: input, now: now)
                modelContext.insert(exercise)
                made.append(exercise.id)
                refs[name] = .custom(exercise.id)
            case .leaveOut: continue
            }
        }
        var ids: [UUID] = [], used: Set<ExerciseRef> = []
        for (index, workout) in history.workouts.enumerated() where !known.contains(index) {
            let kept = workout.exercises.compactMap { exercise in refs[exercise.name].map { (exercise, $0) } }
            guard !kept.isEmpty else { continue }
            let row = Workout(
                userId: userId, name: workout.name, startedAt: workout.start, endedAt: max(workout.end, workout.start), routineId: nil,
                routineDayId: nil, notes: workout.notes, source: .imported, now: now
            )
            modelContext.insert(row)
            ids.append(row.id)
            for (position, entry) in kept.enumerated() {
                try insert(entry.0, ref: entry.1, isHalved: halved.contains(entry.0.name), position: position, workoutId: row.id, userId: userId, now: now)
                used.insert(entry.1)
            }
        }
        // Exercises made for workouts that all turned out to be here already would only litter the library.
        let usedIds = Set(used.compactMap(\.customId))
        for exercise in try modelContext.fetch(FetchDescriptor<CustomExercise>(predicate: #Predicate { $0.userId == userId }))
        where made.contains(exercise.id) && !usedIds.contains(exercise.id) {
            modelContext.delete(exercise)
        }
        try modelContext.save()
        let receipt = ImportReceipt(date: now, workoutIds: ids, customExerciseIds: made.filter(usedIds.contains), alreadyHere: known.count)
        return Outcome(receipt: receipt, refs: used)
    }

    private func insert(
        _ exercise: ImportedHistory.Exercise, ref: ExerciseRef, isHalved: Bool, position: Int, workoutId: UUID, userId: UUID, now: Date
    ) throws {
        var sets = exercise.sets, notes = exercise.notes
        if isHalved { for index in sets.indices { sets[index].weightKg /= 2 } }
        // On an assisted exercise the number is help. Stored as load it would count as weight lifted, so it goes in the note.
        if ExerciseMatcher.isAssisted(exercise.name) {
            let help = sets.map(\.weightKg).filter { $0 > 0 }.map { "−\($0.formatted(.number.precision(.fractionLength(0...1)))) kg" }
            if !help.isEmpty { notes = ([notes] + [help.joined(separator: ", ")]).compactMap { $0 }.joined(separator: "\n") }
            for index in sets.indices { sets[index].weightKg = 0 }
        }
        let row = WorkoutExercise(
            userId: userId, workoutId: workoutId, position: position, ref: ref, supersetGroup: exercise.supersetGroup, notes: notes, now: now
        )
        modelContext.insert(row)
        for (index, input) in sets.enumerated() {
            modelContext.insert(SetEntry(userId: userId, workoutExerciseId: row.id, position: index, input: try input.validated(), now: now))
        }
    }

    private func ownExercise(named name: String, userId: UUID) throws -> UUID? {
        try modelContext.fetch(FetchDescriptor<CustomExercise>(predicate: #Predicate { $0.userId == userId && $0.deletedAt == nil }))
            .first { SearchFolding.fold($0.name) == SearchFolding.fold(name) }?.id
    }

    func remove(_ receipt: ImportReceipt, userId: UUID, now: Date) throws -> Set<ExerciseRef> {
        let ids = receipt.workoutIds
        let workouts = try modelContext.fetch(
            FetchDescriptor<Workout>(predicate: #Predicate { ids.contains($0.id) && $0.userId == userId && $0.deletedAt == nil })
        )
        let live = workouts.map(\.id)
        let rows = try modelContext.fetch(
            FetchDescriptor<WorkoutExercise>(predicate: #Predicate { live.contains($0.workoutId) && $0.deletedAt == nil })
        )
        let rowIds = rows.map(\.id)
        for set in try modelContext.fetch(
            FetchDescriptor<SetEntry>(predicate: #Predicate { rowIds.contains($0.workoutExerciseId) && $0.deletedAt == nil })
        ) { set.markDeleted(at: now) }
        rows.forEach { $0.markDeleted(at: now) }
        workouts.forEach { $0.markDeleted(at: now) }
        let customIds = receipt.customExerciseIds
        for exercise in try modelContext.fetch(FetchDescriptor<CustomExercise>(predicate: #Predicate { customIds.contains($0.id) && $0.deletedAt == nil })) {
            let id: UUID? = exercise.id
            let inWorkouts = try modelContext.fetch(
                FetchDescriptor<WorkoutExercise>(predicate: #Predicate { $0.customExerciseId == id && $0.deletedAt == nil })
            ).contains { $0.deletedAt == nil }
            let inPrograms = try modelContext.fetchCount(
                FetchDescriptor<RoutineExercise>(predicate: #Predicate { $0.customExerciseId == id && $0.deletedAt == nil })
            ) > 0
            if !inWorkouts, !inPrograms { exercise.markDeleted(at: now) }
        }
        try modelContext.save()
        return Set(rows.compactMap(\.ref))
    }
}
