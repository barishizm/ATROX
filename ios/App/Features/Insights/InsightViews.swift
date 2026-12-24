import DataKit
import DesignSystem
import SwiftUI

/// One insight: its icon beside the title, the text across the whole card, then one quiet action; dismiss sits top right.
struct InsightCardView: View {
    let item: InsightItem
    var onAction: () -> Void
    var onDismiss: (() -> Void)?

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.md) {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    AdaptiveRow(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                        Image(systemName: item.icon).font(DSFont.headline).foregroundStyle(DSColor.accent).accessibilityHidden(true)
                        Text(verbatim: item.title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    // Room for the dismiss button, which sits over the corner.
                    .padding(.trailing, onDismiss == nil ? 0 : HitTarget.minimum - Spacing.sm)
                    Text(verbatim: item.body).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .topTrailing) {
                    if let onDismiss {
                        Button(action: onDismiss) {
                            Image(systemName: "xmark").font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textTertiary)
                                .frame(width: HitTarget.minimum, height: HitTarget.minimum)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .offset(x: Spacing.sm, y: -Spacing.sm - Spacing.xs)
                        .accessibilityLabel(Text("insight.dismiss"))
                        .accessibilityIdentifier("insight-dismiss")
                    }
                }
                Button(action: onAction) {
                    HStack(spacing: Spacing.xs) {
                        Text(verbatim: item.actionTitle).lineLimit(1).minimumScaleFactor(0.8)
                        Image(systemName: "arrow.right").font(DSFont.footnote.weight(.semibold)).accessibilityHidden(true)
                    }
                    .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                    .padding(.horizontal, Spacing.md)
                    .frame(minHeight: HitTarget.minimum)
                    .dsChromeSurface(DSButtonShape(), interactive: true)
                    .contentShape(DSButtonShape())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityIdentifier("insight-action")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("insight-card")
    }
}

/// Analysis tab section: what stands out now, then the earlier insights as one quiet list.
struct InsightsSection: View {
    let model: InsightsModel
    var onAction: (InsightItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            if model.current.isEmpty {
                Card {
                    HStack(alignment: .top, spacing: Spacing.md) {
                        Image(systemName: model.isLoading ? "sparkle.magnifyingglass" : "checkmark")
                            .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.success)
                            .frame(width: 36, height: 36)
                            .background(DSColor.success.opacity(0.14), in: Circle())
                            .accessibilityHidden(true)
                        Text(model.isLoading ? "insight.loading" : "insight.empty").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .accessibilityIdentifier("insight-empty")
            } else {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    ForEach(model.current) { item in
                        InsightCardView(item: item, onAction: { onAction(item) }, onDismiss: { Task { await model.dismiss(item) } })
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    }
                }
                .dsAnimation(DSMotion.move, value: model.current.map(\.id))
            }
            if !model.history.isEmpty { history }
        }
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("insight.history")
            Card(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(model.history.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { Divider().overlay(DSColor.separator).padding(.leading, Spacing.md + 28 + Spacing.sm) }
                        HStack(alignment: .top, spacing: Spacing.sm) {
                            Image(systemName: item.icon).foregroundStyle(DSColor.textTertiary).frame(width: 28).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: Spacing.xxs) {
                                Text(verbatim: item.title).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                Text(item.insight.dismissedAt == nil ? "insight.history.resolved" : "insight.history.dismissed")
                                    .font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(Spacing.md)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .accessibilityIdentifier("insight-history")
    }
}

/// "Add a pulling exercise": the suggested exercises of an insight.
struct InsightSuggestionsSheet: View {
    let sheet: InsightActions.SuggestionSheet
    var onSelect: (String) -> Void

    var body: some View {
        NavigationStack {
            List {
                if sheet.suggestions.isEmpty {
                    Text("insight.suggestions.empty").foregroundStyle(DSColor.textSecondary)
                }
                ForEach(sheet.suggestions) { suggestion in
                    Button { onSelect(suggestion.id) } label: {
                        Text(verbatim: suggestion.name).foregroundStyle(DSColor.textPrimary)
                    }
                    .accessibilityIdentifier("insight-suggestion-\(suggestion.id)")
                }
            }
            .navigationTitle("insight.suggestions.title")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top) {
                Text(verbatim: sheet.title).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    .padding(.horizontal, Spacing.md).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .flatSheet([.medium])
    }
}
