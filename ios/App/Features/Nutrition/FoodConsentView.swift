import DesignSystem
import SwiftUI

/// Consent for sending meal photos and descriptions to the AI provider (App Store 5.1.2(i)). Nothing is requested before
/// "I agree"; a change in what is said, not only in how, needs a new `ConsentVersions.foodAISharing` (and the same value on the server).
struct FoodConsentView: View {
    let model: FoodConsentModel
    var onFinish: () -> Void = {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Image(systemName: "camera.viewfinder").font(DSFont.icon(.huge, weight: .regular)).foregroundStyle(DSColor.accent).accessibilityHidden(true)
                    Text("food.consent.title").font(DSFont.title)
                    Text("food.consent.intro").font(DSFont.body).foregroundStyle(DSColor.textSecondary)
                }
                row("arrow.up.circle", "food.consent.sent.title", "food.consent.sent.body")
                row("building.2", "food.consent.recipient.title", "food.consent.recipient.body")
                row("lock", "food.consent.notsent.title", "food.consent.notsent.body")
                row("bubble.left.and.bubble.right", "food.consent.coach.title", "food.consent.coach.body")
                Text("food.consent.withdraw").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.lg)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { answers }
        .background(DSColor.background)
        .screenIdentifier("food-consent")
    }

    private var answers: some View {
        VStack(spacing: Spacing.sm) {
            if model.failed { Text("coach.consent.failed").font(DSFont.footnote).foregroundStyle(DSColor.error) }
            Button { Task { await model.accept(); onFinish() } } label: {
                ConsentButtonLabel(title: "food.consent.accept", isSaving: model.isSaving)
            }
                .buttonStyle(.dsGlass(.primary))
                .accessibilityIdentifier("food-consent-accept")
            Button { Task { await model.decline(); onFinish() } } label: {
                Text("food.consent.decline").font(DSFont.body).foregroundStyle(DSColor.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: HitTarget.minimum).contentShape(.rect)
            }
                .buttonStyle(.plain)
                .accessibilityIdentifier("food-consent-decline")
        }
        .disabled(model.isSaving)
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.sm)
        .background(DSColor.background)
    }

    private func row(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Image(systemName: symbol).font(DSFont.icon(.regular)).foregroundStyle(DSColor.textSecondary)
                .frame(minWidth: Spacing.xl).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title).font(DSFont.headline)
                Text(text).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// "I agree" with a spinner over it while the answer travels to the server.
struct ConsentButtonLabel: View {
    let title: LocalizedStringKey
    let isSaving: Bool

    var body: some View {
        Text(title).opacity(isSaving ? 0 : 1).frame(maxWidth: .infinity).overlay { if isSaving { ProgressView() } }
    }
}
