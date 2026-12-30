import DataKit
import DesignSystem
import SwiftUI

/// One insight: what it is about as a picture, the finding, its numbers as bars or a curve, what to do about it, and the one way on
/// where there is one.
struct InsightCardView: View {
    let item: InsightItem
    var onAction: (() -> Void)?
    var onDismiss: (() -> Void)?

    var body: some View {
        ProfileGroup {
            VStack(alignment: .leading, spacing: Spacing.md) {
                HStack(spacing: Spacing.sm + 4) {
                    InsightMark(subject: item.subject)
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(verbatim: item.title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                        if let picture = item.picture {
                            Text(verbatim: picture.caption).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let onDismiss { dismiss(onDismiss) }
                }
                if let picture = item.picture { InsightPictureView(content: picture.content) }
                if let text = item.picture == nil ? item.body : item.advice {
                    Text(verbatim: text).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(Spacing.md)
            if let onAction { way(onAction) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("insight-card")
    }

    @ViewBuilder private func way(_ action: @escaping () -> Void) -> some View {
        ProfileDivider(inset: Spacing.md)
        Button(action: action) {
            HStack(spacing: Spacing.sm) {
                Text(verbatim: item.actionTitle).font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                Spacer(minLength: 0)
                ProfileChevron()
            }
            .padding(.horizontal, Spacing.md)
            .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .accessibilityIdentifier("insight-action")
    }

    private func dismiss(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark").font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textTertiary)
                .frame(width: HitTarget.minimum, height: HitTarget.minimum)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The mark stands on the card's edge line, its touch area around it.
        .padding(.trailing, -Spacing.md)
        .accessibilityLabel(Text("insight.dismiss"))
        .accessibilityIdentifier("insight-dismiss")
    }
}

/// The muscle, the exercise or the symbol at the head of an insight, all of one size.
private struct InsightMark: View {
    let subject: InsightSubject
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if !typeSize.isAccessibilitySize {
            switch subject {
            case .muscle(let muscle): MusclePicture(muscle)
            case .exercise(let fileName): ExerciseThumbnail(fileName: fileName, size: 44)
            case .symbol(let name):
                Image(systemName: name).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(DSColor.surfaceOverlay, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
                    .accessibilityHidden(true)
            }
        }
    }
}

private struct InsightPictureView: View {
    let content: InsightPicture.Content
    @ScaledMetric(relativeTo: .subheadline) private var height: CGFloat = 48

    var body: some View {
        switch content {
        case .compare(let rows, let whole): MiniCompare(rows, whole: whole)
        // Five kilograms at least: a plateau has to look like one.
        case .curve(let points): MiniLine(points, span: 5).frame(height: height)
        }
    }
}

/// Analysis tab section: what stands out now, then the earlier insights as one quiet list.
struct InsightsSection: View {
    let model: InsightsModel
    var onAction: (InsightItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            if !model.current.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.sm + 4) {
                    ForEach(model.current) { item in
                        InsightCardView(item: item, onAction: { onAction(item) }, onDismiss: { Task { await model.dismiss(item) } })
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    }
                }
                .dsAnimation(DSMotion.move, value: model.current.map(\.id))
            } else {
                empty
            }
            if !model.history.isEmpty { history }
        }
        .padding(.top, Spacing.xs)
    }

    /// What is watched, so that a page without a finding is no page without a purpose.
    private var empty: some View {
        PageOutline(message: "insight.empty", title: "insight.watch.title", rows: [
            .init(symbol: "arrow.left.arrow.right", title: "insight.watch.balance", note: "insight.watch.balance.note"),
            .init(symbol: "chart.line.uptrend.xyaxis", title: "insight.watch.pace", note: "insight.watch.pace.note"),
            .init(symbol: "calendar", title: "insight.watch.missed", note: "insight.watch.missed.note"),
        ])
        .accessibilityIdentifier("insight-empty")
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: Spacing.sm + 4) {
            WorkoutSectionTitle("insight.history")
            ProfileGroup {
                ForEach(model.history) { item in
                    if item.id != model.history.first?.id { ProfileDivider() }
                    HStack(spacing: Spacing.md) {
                        ProfileIcon(systemImage: item.icon)
                        VStack(alignment: .leading, spacing: Spacing.xxs) {
                            Text(verbatim: item.title).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                            Text(item.insight.dismissedAt == nil ? "insight.history.resolved" : "insight.history.dismissed")
                                .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm + 4)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .accessibilityElement(children: .contain)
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
                        HStack(spacing: Spacing.md) {
                            ExerciseThumbnail(fileName: suggestion.thumbnail, size: 56)
                            Text(verbatim: suggestion.name).font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                            ProfileChevron()
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("insight-suggestion-\(suggestion.id)")
                }
                .listRowBackground(DSColor.field)
            }
            .scrollContentBackground(.hidden)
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
