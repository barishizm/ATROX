import DataKit
import DesignSystem
import SwiftUI

/// Weekly summary (P070): swipeable story cards or a plain list, with access to earlier weeks.
struct WeeklySummaryView: View {
    private enum Layout: String, CaseIterable, Identifiable {
        case stories, list
        var id: String { rawValue }
    }

    @Environment(AppContainer.self) private var container
    @State private var model: WeeklySummaryModel?
    @State private var failed = false
    @State private var layout: Layout = .stories

    var body: some View {
        Group {
            if let model {
                content(model)
            } else if failed {
                ErrorState(message: "weekly.error") { Task { await prepare() } }
            } else {
                LoadingState()
            }
        }
        .workoutScreen()
        .navigationTitle("weekly.title")
        .navigationBarTitleDisplayMode(.inline)
        .task { await prepare() }
        .screenIdentifier("weekly-summary-root")
    }

    @ViewBuilder
    private func content(_ model: WeeklySummaryModel) -> some View {
        if model.isLoading {
            LoadingState()
        } else if let week = model.selected {
            VStack(spacing: Spacing.md) {
                header(model, week)
                if layout == .stories { stories(week) } else { list(week) }
            }
            .padding(.top, Spacing.sm)
        }
    }

    private func header(_ model: WeeklySummaryModel, _ week: WeeklySummaryModel.Week) -> some View {
        VStack(spacing: Spacing.sm) {
            Menu {
                ForEach(model.weeks) { option in
                    Button {
                        model.selectedId = option.id
                    } label: {
                        Text(verbatim: option.isCurrent ? "\(option.title) ★" : option.title)
                    }
                }
            } label: {
                Label { Text(verbatim: week.title) } icon: { Image(systemName: "calendar") }
                    .font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(minHeight: HitTarget.minimum)
                    // Room for the share button on the right.
                    .padding(.horizontal, HitTarget.minimum + Spacing.md)
            }
            .accessibilityIdentifier("weekly-week-picker")
            CapsulePicker(items: [Layout.stories, .list], selection: $layout, title: { $0 == .stories ? "weekly.layout.stories" : "weekly.layout.list" }) {
                "weekly-layout-\($0 == .stories ? "stories" : "list")"
            }
            .padding(.horizontal, Spacing.md)
            .accessibilityIdentifier("weekly-layout")
        }
        .overlay(alignment: .topTrailing) { WeeklyShareButton(week: week).padding(.trailing, Spacing.md) }
    }

    private func stories(_ week: WeeklySummaryModel.Week) -> some View {
        TabView {
            ForEach(week.cards) { card in
                StoryCardView(card: card).padding(.horizontal, Spacing.md).padding(.bottom, Spacing.xl)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .id(week.id)
        .accessibilityIdentifier("weekly-stories")
    }

    private func list(_ week: WeeklySummaryModel.Week) -> some View {
        ScrollView {
            VStack(spacing: Spacing.sm) {
                ForEach(week.cards) { card in
                    Card {
                        HStack(alignment: .top, spacing: Spacing.md) {
                            Image(systemName: card.icon).foregroundStyle(DSColor.accent).frame(width: 28).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: Spacing.xs) {
                                HStack {
                                    Text(verbatim: card.title).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                                    Spacer()
                                    if !card.value.isEmpty {
                                        Text(verbatim: card.value).font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                                    }
                                }
                                if card.isLoading {
                                    Text(verbatim: "Placeholder comment text that stands in while the coach writes.")
                                        .font(DSFont.callout).redacted(reason: .placeholder)
                                }
                                ForEach(card.lines, id: \.self) { line in
                                    Text(verbatim: line).font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                                }
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(Spacing.md)
        }
        .accessibilityIdentifier("weekly-list")
    }

    private func prepare() async {
        guard model == nil else { return }
        guard let created = await container.makeWeeklySummaryModel() else {
            failed = true
            return
        }
        failed = false
        model = created
        await created.load()
    }
}

private struct StoryCardView: View {
    let card: WeeklyCard

    var body: some View {
        Card {
            VStack(spacing: Spacing.md) {
                if !card.value.isEmpty {
                    Text(verbatim: card.value).font(.system(size: 64, weight: .heavy).width(.condensed).monospacedDigit())
                        .foregroundStyle(DSColor.textPrimary)
                        .minimumScaleFactor(0.4).lineLimit(1)
                }
                Label { Text(verbatim: card.title) } icon: { Image(systemName: card.icon).foregroundStyle(DSColor.accent) }
                    .font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                if card.isLoading {
                    Text(verbatim: "Placeholder comment text that stands in while the coach writes.")
                        .font(DSFont.body).multilineTextAlignment(.center).redacted(reason: .placeholder)
                }
                ForEach(card.lines, id: \.self) { line in
                    Text(verbatim: line).font(DSFont.body).foregroundStyle(DSColor.textSecondary).multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(Spacing.md)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("weekly-card-\(card.kind.rawValue)")
    }
}
