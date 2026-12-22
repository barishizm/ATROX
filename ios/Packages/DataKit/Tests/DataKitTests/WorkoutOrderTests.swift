@testable import DataKit
import Foundation
import Testing

@Suite("Workout order")
struct WorkoutOrderTests {
    /// Names the sets "a1", "a2", "b1" …; `done` lists the completed ones, oldest first.
    private struct Plan {
        var workout: WorkoutSnapshot
        var names: [UUID: String]

        init(_ exercises: [(name: String, group: Int?, types: [SetType])], done: [String] = []) {
            var names: [UUID: String] = [:]
            let workoutId = UUID()
            let rows = exercises.enumerated().map { position, exercise in
                let rowId = UUID()
                let sets = exercise.types.enumerated().map { index, type in
                    let id = UUID(), name = "\(exercise.name)\(index + 1)"
                    names[id] = name
                    let when = done.firstIndex(of: name)
                    return SetSnapshot(
                        id: id, workoutExerciseId: rowId, position: index,
                        input: SetInput(weightKg: 50, reps: 5, setType: type, isCompleted: when != nil),
                        updatedAt: Date(timeIntervalSince1970: Double(when ?? 0))
                    )
                }
                return WorkoutExerciseSnapshot(
                    id: rowId, workoutId: workoutId, position: position, ref: .catalog(exercise.name),
                    supersetGroup: exercise.group, notes: nil, sets: sets
                )
            }
            let start = Date(timeIntervalSince1970: 0)
            workout = WorkoutSnapshot(
                id: workoutId, userId: UUID(), name: nil, startedAt: start, endedAt: nil, routineId: nil, routineDayId: nil,
                notes: nil, source: .manual, rating: nil, healthKitUUID: nil, createdAt: start, updatedAt: start,
                syncState: .pending, exercises: rows
            )
            self.names = names
        }

        var order: WorkoutOrder { WorkoutOrder(workout) }
        var sequence: [String] { order.steps.compactMap { names[$0.setId] } }
        var current: String? { order.current.flatMap { names[$0] } }
        func rests(after name: String) -> Bool {
            guard let id = names.first(where: { $0.value == name })?.key else { return false }
            return order.restsAfter(id)
        }
    }

    private let three: [SetType] = [.working, .working, .working]

    @Test func plainExercisesGoTopToBottom() {
        let plan = Plan([("a", nil, three), ("b", nil, [.working])])
        #expect(plan.sequence == ["a1", "a2", "a3", "b1"])
        #expect(plan.current == "a1")
    }

    @Test func supersetsAlternateAfterTheirWarmups() {
        let plan = Plan([("a", 1, [.warmup, .working, .working]), ("b", 1, three), ("c", nil, [.working])])
        #expect(plan.sequence == ["a1", "a2", "b1", "a3", "b2", "b3", "c1"])
    }

    @Test func neighbouringGroupsStayApart() {
        let plan = Plan([("a", 1, [.working, .working]), ("b", 2, [.working, .working])])
        #expect(plan.sequence == ["a1", "a2", "b1", "b2"])
        #expect(plan.rests(after: "a1"))
    }

    @Test func restComesAfterTheRound() {
        let exercises: [(String, Int?, [SetType])] = [("a", 1, three), ("b", 1, three), ("c", nil, [.working])]
        #expect(!Plan(exercises, done: ["a1"]).rests(after: "a1"))
        #expect(Plan(exercises, done: ["a1", "b1"]).rests(after: "b1"))
        #expect(Plan(exercises, done: ["a1", "b1", "a2", "b2", "a3", "b3"]).rests(after: "b3"), "another exercise follows")
    }

    @Test func aRoundDoneInTheOtherOrderIsFinishedFirst() {
        let exercises: [(String, Int?, [SetType])] = [("a", 1, three), ("b", 1, three)]
        #expect(Plan(exercises, done: ["b1"]).current == "a1")
        #expect(!Plan(exercises, done: ["b1"]).rests(after: "b1"))
        #expect(Plan(exercises, done: ["b1", "a1"]).rests(after: "a1"))
    }

    @Test func theMarkerFollowsALifterWhoSkipsAhead() {
        let exercises: [(String, Int?, [SetType])] = [("a", nil, three), ("b", nil, three)]
        #expect(Plan(exercises, done: ["b1"]).current == "b2")
        #expect(Plan(exercises, done: ["b1", "b2", "b3"]).current == "a1", "back to what was skipped")
    }

    @Test func aCorrectionToAnOlderSetDoesNotMoveTheMarker() throws {
        // "a1" was edited after "b1" was ticked, so its row is the newest.
        let plan = Plan([("a", nil, three), ("b", nil, three)], done: ["b1", "a1"])
        let b1 = try #require(plan.names.first { $0.value == "b1" }?.key)
        let known = WorkoutOrder(plan.workout, lastCompleted: b1)
        #expect(known.current.flatMap { plan.names[$0] } == "b2")
    }

    @Test func aSetTakenBackIsTheNextOne() throws {
        let plan = Plan([("a", nil, three)], done: ["a1"])
        let a2 = try #require(plan.names.first { $0.value == "a2" }?.key)
        #expect(WorkoutOrder(plan.workout, lastCompleted: a2).current == a2)
    }

    @Test func nothingIsNextAfterTheLastSet() {
        let plan = Plan([("a", nil, [.working])], done: ["a1"])
        #expect(plan.current == nil)
        #expect(!plan.rests(after: "a1"))
    }
}
