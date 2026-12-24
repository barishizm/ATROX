import DataKit
import DesignSystem
import SwiftUI
import UIKit

/// Cooking mode: one step per page in large type, swipe or tap through, and the screen stays on while it is open.
struct RecipeCookingView: View {
    let name: String
    let steps: [String]
    @Environment(\.dismiss) private var dismiss
    @State private var index: Int? = 0
    /// Keep-awake as it was before cooking mode (a workout may already hold it on).
    @State private var idleTimerWasDisabled = false

    private var current: Int { index ?? 0 }
    private var isLast: Bool { current >= steps.count - 1 }

    var body: some View {
        VStack(spacing: Spacing.lg) {
            topBar
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { offset, step in
                        page(number: offset + 1, text: step)
                            .containerRelativeFrame(.horizontal)
                            .id(offset)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $index)
            .scrollIndicators(.hidden)
            controls
        }
        .padding(.vertical, Spacing.md)
        .background(DSColor.background.ignoresSafeArea())
        .onAppear {
            idleTimerWasDisabled = UIApplication.shared.isIdleTimerDisabled
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = idleTimerWasDisabled }
        .screenIdentifier("recipe-cooking")
    }

    private var topBar: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("nutrition.recipes.cook.title").dsLabel()
                    Text(verbatim: name).font(DSFont.headline).foregroundStyle(DSColor.textPrimary).lineLimit(1)
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(DSFont.icon(.regular, weight: .bold))
                        .foregroundStyle(DSColor.textPrimary)
                        .frame(width: 40, height: 40)
                        .dsGlassFill(cornerRadius: Radius.lg, interactive: true)
                }
                .accessibilityLabel(Text("nutrition.recipes.cook.close"))
                .accessibilityIdentifier("recipe-cooking-close")
            }
            HStack(spacing: Spacing.xs) {
                ForEach(steps.indices, id: \.self) { step in
                    Capsule()
                        .fill(step <= current ? DSColor.accentFill : DSColor.surfaceRaised)
                        .frame(height: 4)
                }
            }
            .dsAnimation(DSMotion.move, value: current)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, Spacing.md)
    }

    private func page(number: Int, text: String) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                Text("nutrition.recipes.cook.step \(number) \(steps.count)")
                    .font(DSFont.subheadline.weight(.semibold))
                    .foregroundStyle(DSColor.accent)
                    .padding(.horizontal, Spacing.md)
                    .padding(.vertical, Spacing.xs + 2)
                    .background(DSColor.accent.opacity(0.15), in: Capsule())
                Text(verbatim: text)
                    .font(DSFont.title)
                    .foregroundStyle(DSColor.textPrimary)
                    .lineSpacing(6)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Spacing.lg)
            .padding(.top, Spacing.xl)
        }
        .scrollIndicators(.hidden)
    }

    private var controls: some View {
        HStack(spacing: Spacing.sm) {
            SecondaryButton("nutrition.recipes.cook.previous", systemImage: "chevron.left") { go(to: current - 1) }
                .opacity(current == 0 ? 0.4 : 1)
                .allowsHitTesting(current > 0)
            if isLast {
                PrimaryButton("nutrition.recipes.cook.done", systemImage: "checkmark") {
                    Haptics.play(.success)
                    dismiss()
                }
                .accessibilityIdentifier("recipe-cooking-done")
            } else {
                PrimaryButton("nutrition.recipes.cook.next", systemImage: "chevron.right") { go(to: current + 1) }
                    .accessibilityIdentifier("recipe-cooking-next")
            }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, Spacing.md)
    }

    private func go(to step: Int) {
        guard steps.indices.contains(step) else { return }
        withMotion(DSMotion.move) { index = step }
    }
}
