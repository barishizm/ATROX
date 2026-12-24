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
    @Environment(\.dismiss) private var dismiss
    @State private var model: WeeklySummaryModel?
    @State private var failed = false
    @State private var story = 0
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
                // A week with a single card has nothing to list or to leaf through; it leads on to the next workout.
                if layout == .stories || week.cards.count == 1 { stories(week) } else { list(week) }
                if week.summary.isEmpty {
                    PrimaryButton("weekly.restart.cta") { dismiss() }
                        .padding(.horizontal, Spacing.md).padding(.bottom, Spacing.lg)
                        .accessibilityIdentifier("weekly-restart")
                }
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
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .frame(minHeight: HitTarget.minimum)
                    // Room for the share button on the right.
                    .padding(.horizontal, HitTarget.minimum + Spacing.md)
            }
            .accessibilityIdentifier("weekly-week-picker")
            if week.cards.count > 1 {
                CapsulePicker(items: [Layout.stories, .list], selection: $layout, title: { $0 == .stories ? "weekly.layout.stories" : "weekly.layout.list" }) {
                    "weekly-layout-\($0 == .stories ? "stories" : "list")"
                }
                .padding(.horizontal, Spacing.md)
                .accessibilityIdentifier("weekly-layout")
            }
        }
        .overlay(alignment: .topTrailing) {
            if !week.summary.isEmpty { WeeklyShareButton(week: week).padding(.trailing, Spacing.md) }
        }
    }

    private func stories(_ week: WeeklySummaryModel.Week) -> some View {
        VStack(spacing: Spacing.md) {
            TabView(selection: $story) {
                ForEach(Array(week.cards.enumerated()), id: \.element.id) { index, card in
                    StoryCardView(card: card).padding(.horizontal, Spacing.md).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            if week.cards.count > 1 {
                HStack(spacing: Spacing.xs) {
                    ForEach(week.cards.indices, id: \.self) { index in
                        Capsule().fill(index == story ? DSColor.textPrimary : DSColor.textTertiary)
                            .frame(width: index == story ? 20 : 8, height: 8)
                    }
                }
                .dsAnimation(DSMotion.state, value: story)
                .accessibilityHidden(true)
                .padding(.bottom, Spacing.md)
            }
        }
        .onAppear { story = 0 }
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
                                        .font(DSFont.subheadline).redacted(reason: .placeholder)
                                }
                                ForEach(card.lines, id: \.self) { line in
                                    Text(verbatim: line).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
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

/// One figure of the week over a full-height photograph.
private struct StoryCardView: View {
    let card: WeeklyCard

    private var art: TrainingArt {
        switch card.kind {
        case .workouts: .full
        case .volume: .deadlift2
        case .records: .clap
        case .scores: .shoulders2
        case .muscles: .pull2
        case .insight: .rack
        case .coach: .chalk
        case .restart: .locker
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.xl, style: .continuous)
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Spacer(minLength: 0)
            Label { Text(verbatim: card.title) } icon: { Image(systemName: card.icon).foregroundStyle(DSColor.highlight) }
                .font(DSFont.headline).foregroundStyle(.white).lineLimit(3).minimumScaleFactor(0.6)
            if !card.value.isEmpty {
                Text(verbatim: card.value).dsHero(.clock).foregroundStyle(.white)
                    .minimumScaleFactor(0.35).lineLimit(1)
                    // The stroke of "4/4" hangs below the line.
                    .padding(.bottom, Spacing.sm)
            }
            if card.isLoading {
                Text(verbatim: "Placeholder comment text that stands in while the coach writes.")
                    .font(DSFont.body).redacted(reason: .placeholder)
            }
            ForEach(card.lines, id: \.self) { line in
                Text(verbatim: line).font(DSFont.body).foregroundStyle(.white.opacity(0.85)).minimumScaleFactor(0.6)
            }
        }
        // One card is one page and cannot scroll, so its words stop growing where the longest card still fits.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(Spacing.lg)
        .padding(.bottom, Spacing.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background {
            Color.black
                .overlay { art.image.resizable().scaledToFill() }
                .overlay {
                    LinearGradient(
                        colors: [.black.opacity(0.05), .black.opacity(0.35), .black.opacity(0.95)],
                        startPoint: UnitPoint(x: 0.5, y: 0.2), endPoint: UnitPoint(x: 0.5, y: 0.95)
                    )
                }
                .accessibilityHidden(true)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("weekly-card-\(card.kind.rawValue)")
    }
}
