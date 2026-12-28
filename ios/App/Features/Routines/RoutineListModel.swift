import DataKit
import DesignSystem
import Foundation
import Observation

/// The user's programs (P033): list, create, duplicate, delete (with undo) and the "active program" choice.
@MainActor
@Observable
final class RoutineListModel {
    enum LoadState: Equatable { case loading, loaded, failed }

    let userId: UUID
    let plan: RoutinePlanStore
    private(set) var loadState: LoadState = .loading
    private(set) var routines: [RoutineSnapshot] = []
    /// The program that was just deleted; the list offers to bring it back.
    private(set) var lastDeleted: RoutineSnapshot?
    /// Active program and weekly plan from before the delete, put back by `undoDelete`.
    private var planBeforeDelete: RoutinePlanStore.Snapshot?
    var errorOccurred = false

    private let repository: any RoutineRepository
    /// False while the account's programs are still coming from the server.
    private let hasEverything: @MainActor () async -> Bool

    init(
        userId: UUID, repository: any RoutineRepository, plan: RoutinePlanStore, hasEverything: @escaping @MainActor () async -> Bool = { true }
    ) {
        self.hasEverything = hasEverything
        self.userId = userId
        self.repository = repository
        self.plan = plan
    }

    func load() async {
        do {
            // Asked before the read: programs that arrive in between must not look deleted.
            let isComplete = await hasEverything()
            routines = try await repository.all(userId: userId)
            // Right after signing in the list is empty or half there; the weekly plan waits for the rest.
            if isComplete {
                plan.prune(
                    validDayIds: Set(routines.flatMap(\.days).map(\.id)), validRoutineIds: Set(routines.map(\.id))
                )
            }
            loadState = .loaded
        } catch {
            if routines.isEmpty { loadState = .failed } else { errorOccurred = true }
        }
    }

    /// Creates a program with one empty day and returns its id.
    func create(name: String, firstDayName: String) async -> UUID? {
        do {
            let routine = try await repository.create(name: name, notes: nil, userId: userId)
            try await repository.addDay(routineId: routine.id, name: firstDayName)
            if routines.isEmpty { plan.setActive(routine.id) }
            await load()
            return routine.id
        } catch {
            errorOccurred = true
            return nil
        }
    }

    func duplicate(_ id: UUID, name: String) async {
        do {
            _ = try await repository.duplicate(routineId: id, name: name)
            await load()
        } catch {
            errorOccurred = true
        }
    }

    func delete(_ id: UUID) async {
        guard let snapshot = routines.first(where: { $0.id == id }) else { return }
        do {
            let planBefore = plan.snapshot
            try await repository.delete(id: id)
            Haptics.play(HapticMoment.removed)
            lastDeleted = snapshot
            planBeforeDelete = planBefore
            await load()
        } catch {
            errorOccurred = true
        }
    }

    func undoDelete() async {
        guard let snapshot = lastDeleted else { return }
        lastDeleted = nil
        do {
            try await repository.restore(snapshot)
            Haptics.play(HapticMoment.restored)
            await load()
            if let planBefore = planBeforeDelete {
                plan.restore(
                    planBefore, validDayIds: Set(routines.flatMap(\.days).map(\.id)), validRoutineIds: Set(routines.map(\.id))
                )
            }
        } catch {
            errorOccurred = true
        }
    }

    func dismissUndo() {
        lastDeleted = nil
        planBeforeDelete = nil
    }

    func setActive(_ id: UUID) { plan.setActive(id) }
}
