import DesignSystem
import Foundation
import SwiftUI

/// Taking back a removal in the running workout. Nothing asks "are you sure?" first: a wrong swipe between two sets is
/// put right with one tap instead.
extension ActiveWorkoutModel {
    struct Undo: Identifiable, Equatable {
        enum Kind: Equatable {
            case set(UUID)
            case exercise(UUID, replacement: UUID?)
        }

        /// Seconds the offer stands.
        static let duration: TimeInterval = 6

        let id = UUID()
        let kind: Kind
        let exerciseName: String
        let expiresAt = Date(timeIntervalSinceNow: Self.duration)
    }

    /// Sets done on an exercise that replaced another would be lost by bringing the old one back.
    func undoneBy(completing setId: UUID) -> Bool {
        guard case .exercise(_, let replacement?)? = undo?.kind else { return false }
        return exerciseId(ofSet: setId) == replacement
    }

    func undoRemoval() async {
        guard let undo else { return }
        self.undo = nil
        await run {
            switch undo.kind {
            case .set(let id): try await self.session.restoreSet(id)
            case .exercise(let id, let replacement): try await self.session.restoreExercise(id, replacement: replacement)
            }
        }
    }
}

/// "Bench Press removed · Undo", for a few seconds above the rest timer.
struct WorkoutUndoBar: View {
    let undo: ActiveWorkoutModel.Undo
    let model: ActiveWorkoutModel

    var body: some View {
        HStack(spacing: Spacing.md) {
            message.font(DSFont.callout).foregroundStyle(DSColor.textPrimary).lineLimit(2)
            Spacer(minLength: 0)
            Button { Task { await model.undoRemoval() } } label: {
                Text("workout.undo").font(DSFont.headline).foregroundStyle(DSColor.accent)
                    .frame(minWidth: HitTarget.minimum, minHeight: HitTarget.minimum).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("workout-undo")
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.xs)
        .background(DSColor.surfaceRaised)
        .task(id: undo.id) {
            // Counted from the removal: closing and reopening the screen does not start the time again.
            try? await Task.sleep(for: .seconds(max(0, undo.expiresAt.timeIntervalSinceNow)))
            if !Task.isCancelled, model.undo?.id == undo.id { model.undo = nil }
        }
        .accessibilityElement(children: .contain)
    }

    private var message: Text {
        switch undo.kind {
        case .set: Text("workout.undo.set \(undo.exerciseName)")
        case .exercise(_, replacement: nil): Text("workout.undo.exercise \(undo.exerciseName)")
        case .exercise: Text("workout.undo.replaced \(undo.exerciseName)")
        }
    }
}
