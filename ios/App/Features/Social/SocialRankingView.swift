import DataKit
import DesignSystem
import SwiftUI

extension RankingPeriod: @retroactive Identifiable {
    public var id: String { rawValue }

    var titleKey: LocalizedStringKey {
        switch self {
        case .score: "social.ranking.tab.score"
        case .weekly: "social.ranking.tab.weekly"
        case .month: "social.ranking.tab.month"
        }
    }
}

/// Ranking among the people I follow (P087): tabs for score, workouts this week and progress this month. The top
/// three stand on a podium, everyone else follows in a list; my row is lit. Only the published score, workout count
/// or change appears here; the other shared sections live on the profile.
struct SocialRankingView: View {
    @State private var model: SocialRankingModel

    init(service: any SocialService) { _model = State(initialValue: SocialRankingModel(service: service)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                CapsulePicker(
                    items: RankingPeriod.allCases,
                    selection: Binding(get: { model.period }, set: { tab in Task { await model.select(tab) } }),
                    title: \.titleKey
                ) { "ranking-tab-\($0.rawValue)" }
                .accessibilityIdentifier("ranking-tabs")
                switch model.phase {
                case .loading: ProgressView().frame(maxWidth: .infinity, minHeight: 160)
                case .failed:
                    ErrorState(message: "social.error.generic") { Task { await model.load() } }.frame(maxWidth: .infinity)
                case .ready: board
                }
            }
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.sm)
            .padding(.bottom, Spacing.xl)
            .profileColumn()
        }
        .scrollIndicators(.hidden)
        .workoutScreen()
        .navigationTitle("social.ranking.title")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await model.load() }
        .task { await model.load() }
        .accessibilityIdentifier("social-ranking")
    }

    @ViewBuilder private var board: some View {
        let ranked = model.current.filter { $0.value != nil }
        let podium = model.hasCompetition ? Array(ranked.prefix(3)) : []
        let rest = model.current.filter { entry in !podium.contains { $0.id == entry.id } }
        if !podium.isEmpty {
            Podium(entries: podium, period: model.period)
        } else {
            MascotState(pose: .trophy, title: "social.ranking.empty.title", message: "social.ranking.empty") {
                NavigationLink(value: ProfileRoute.findPeople) { WorkoutQuietLabel(title: "social.find", systemImage: "person.badge.plus") }
                    .buttonStyle(.dsGlass(.clear))
            }
                .accessibilityIdentifier("ranking-empty")
        }
        if !rest.isEmpty {
            ProfileGroup {
                ForEach(Array(rest.enumerated()), id: \.element.id) { index, entry in
                    if index > 0 { ProfileDivider(inset: 104) }
                    RankingRow(entry: entry, period: model.period)
                }
            }
        }
        // Under the empty podium the words stand in its middle; under a list they begin where the list does.
        let isEmpty = podium.isEmpty && rest.isEmpty
        VStack(alignment: isEmpty ? .center : .leading, spacing: Spacing.xs) {
            if model.period != .weekly, model.myValueMissing { Text("social.ranking.sharing.hint") }
            // Scores are already normalised by sex, age and body weight, so everyone competes on equal terms.
            Text("social.ranking.fair")
        }
        .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        .multilineTextAlignment(isEmpty ? .center : .leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: isEmpty ? .center : .leading)
    }
}

/// First, second and third on steps of three heights: the winner in the middle, brass for first.
private struct Podium: View {
    let entries: [RankingEntry]
    let period: RankingPeriod

    /// 2nd, 1st, 3rd from left to right.
    private var order: [RankingEntry] {
        switch entries.count {
        case 3: [entries[1], entries[0], entries[2]]
        case 2: [entries[1], entries[0]]
        default: entries
        }
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: Spacing.sm) {
            ForEach(order) { entry in
                step(entry)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ranking-podium")
    }

    private func step(_ entry: RankingEntry) -> some View {
        let first = entry.rank == 1
        let tint = first ? DSColor.highlight : (entry.isMe ? DSColor.accent : DSColor.textSecondary)
        let height: CGFloat = first ? 120 : (entry.rank == 2 ? 92 : 74)
        return VStack(spacing: Spacing.xs) {
            ZStack(alignment: .top) {
                AvatarView(avatar: entry.avatar, size: first ? 64 : 52)
                    .overlay(Circle().strokeBorder(tint, lineWidth: first ? 3 : 2))
                if first {
                    Image(systemName: "crown.fill").font(DSFont.icon(.regular, weight: .regular)).foregroundStyle(DSColor.highlight)
                        .offset(y: -18).accessibilityHidden(true)
                }
            }
            Text(verbatim: entry.displayName).font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.8)
            VStack(spacing: Spacing.xxs) {
                Text(verbatim: "\(entry.rank)").font(DSFont.numericMedium).foregroundStyle(tint)
                if let value = entry.value {
                    Text(verbatim: SocialRankingModel.valueText(value, period: period))
                        .font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: height, alignment: .top)
            .padding(.top, Spacing.sm)
            .background(
                LinearGradient(colors: [tint.opacity(0.28), tint.opacity(0.04)], startPoint: .top, endPoint: .bottom),
                in: UnevenRoundedRectangle(topLeadingRadius: Radius.md, topTrailingRadius: Radius.md, style: .continuous)
            )
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(entry.isMe ? "ranking-row-me" : "ranking-row")
    }
}

struct RankingRow: View {
    let entry: RankingEntry
    let period: RankingPeriod

    var body: some View {
        HStack(spacing: Spacing.md) {
            Text(verbatim: entry.value == nil ? "–" : "\(entry.rank)")
                .font(DSFont.numericMedium).foregroundStyle(entry.isMe ? DSColor.accent : DSColor.textSecondary).frame(width: 28)
            AvatarView(avatar: entry.avatar, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: entry.displayName).font(DSFont.headline).foregroundStyle(DSColor.textPrimary).lineLimit(1)
                Text(verbatim: "@\(entry.username)").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).lineLimit(1)
            }
            Spacer(minLength: Spacing.sm)
            if let value = entry.value {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(verbatim: SocialRankingModel.valueText(value, period: period)).font(DSFont.numericMedium).foregroundStyle(DSColor.accent)
                    if entry.isProvisional {
                        // A provisional score is still settling: too few lifts for the full picture.
                        Text("social.ranking.provisional").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    }
                }
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
        .frame(minHeight: HitTarget.button)
        .background(entry.isMe ? DSColor.accent.opacity(0.14) : .clear)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(entry.isMe ? "ranking-row-me" : "ranking-row")
    }
}
