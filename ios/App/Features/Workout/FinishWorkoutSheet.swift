import DesignSystem
import SwiftUI

/// The last question of a workout. One filled answer; going back is quiet, and throwing the workout away is plain red text
/// at the end, so it is never taken for its neighbour.
struct FinishWorkoutSheet: View {
    let prompt: FinishPrompt
    let completed: Int
    let total: Int
    let finish: () -> Void
    let discard: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var height: CGFloat = 320

    var body: some View {
        // Scrolls at the largest text sizes, where it is taller than the screen.
        ScrollView {
            VStack(spacing: Spacing.lg) {
                VStack(spacing: Spacing.sm) {
                    Text(title).font(DSFont.title).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
                    message.font(DSFont.body).foregroundStyle(DSColor.textSecondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: Spacing.sm) {
                    if let primary { WorkoutActionButton(primary) { answer(finish) }.accessibilityIdentifier("finish-confirm") }
                    WorkoutQuietButton(title: "workout.finish.goBack") { dismiss() }.accessibilityIdentifier("finish-back")
                    if canDiscard {
                        Button(role: .destructive) { answer(discard) } label: {
                            Text("workout.finish.discard").font(DSFont.headline).foregroundStyle(DSColor.error)
                                .frame(maxWidth: .infinity, minHeight: HitTarget.button).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("finish-discard")
                    }
                }
            }
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.xl)
            .padding(.bottom, Spacing.md)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .dsGlassSurfaces(false)
        .flatSheet([.height(height)])
    }

    private func answer(_ action: () -> Void) {
        dismiss()
        action()
    }

    private var primary: LocalizedStringKey? {
        switch prompt {
        case .confirm: "workout.finish.action"
        case .openSets: "workout.finish.deleteAndFinish"
        case .short: "workout.finish.save"
        case .empty: nil
        }
    }

    private var canDiscard: Bool {
        switch prompt {
        case .short, .empty: true
        case .confirm, .openSets: false
        }
    }

    private var title: LocalizedStringKey {
        switch prompt {
        case .openSets(let count): "workout.finish.openSets.title \(count)"
        case .short: "workout.finish.short.title"
        case .empty: "workout.finish.empty.title"
        case .confirm: "workout.finish.confirm"
        }
    }

    private var message: Text {
        switch prompt {
        case .confirm: Text("workout.finish.message \(completed) \(total)")
        case .openSets: Text("workout.finish.openSets.message")
        case .short(let open):
            if open > 0 { Text("workout.finish.short.messageOpen \(open)") } else { Text("workout.finish.short.message") }
        case .empty: Text("workout.finish.empty.message")
        }
    }
}

extension FinishPrompt: Identifiable {
    var id: String { String(describing: self) }
}
