import Charts
import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// One muscle (P066): score, contributing exercises with their weights, weekly sets of the last four weeks, trend.
struct MuscleDetailView: View {
    let muscleName: String
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @State private var model: MuscleDetailModel?
    @State private var failed = false

    var body: some View {
        Group {
            if let model, !model.isLoading {
                content(model)
            } else if failed {
                ErrorState(message: "muscles.error") { Task { await prepare() } }
            } else {
                LoadingState()
            }
        }
        .analysisScreen()
        .navigationTitle(Muscle(rawValue: muscleName)?.localizedName(locale: locale) ?? muscleName)
        .navigationBarTitleDisplayMode(.inline)
        .howItWorksButton()
        .task { await prepare() }
        // The page stays open behind the other tabs while a workout is logged.
        .onChange(of: container.dataRevision) { Task { await model?.load() } }
        // The trend comes from snapshots that are written a moment after the workout.
        .onChange(of: model?.scoreRevision) { Task { await model?.load() } }
        .screenIdentifier("muscle-detail-root")
    }

    private func content(_ model: MuscleDetailModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                hero(model)
                if model.isRested { restedSection(model) } else { weeklySection(model) }
                if !model.isRested || model.detail?.contributions.isEmpty == false { contributionsSection(model) }
            }
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.sm)
            .padding(.bottom, Spacing.xl)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: Score

    /// The muscle alone in its level's colour on the figure, the score as the page's one large number, where it lies
    /// in the crowd, and the two figures that move it: this week's sets and the four-week change.
    private func hero(_ model: MuscleDetailModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            AnatomyFigureView(levels: model.score.map { [model.muscle: ScoreLevel(score: $0)] } ?? [:], selected: model.muscle)
                .frame(maxWidth: .infinity, maxHeight: 340)
                .background { StageLight() }
                .accessibilityHidden(true)
            if let score = model.score {
                let level = ScoreLevel(score: score)
                HStack(alignment: .lastTextBaseline, spacing: Spacing.sm) {
                    Text(verbatim: "\(Int(score.rounded()))").dsHero(.stage).foregroundStyle(DSColor.textPrimary)
                    Text(verbatim: level.localizedName(locale: locale)).font(DSFont.title).foregroundStyle(DSColor.level(level))
                }
                .accessibilityElement(children: .combine)
                PopulationField(score: score)
            } else {
                Text("muscles.detail.noScore").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            AdaptiveRow(alignment: .top, spacing: Spacing.sm) {
                Card { WorkoutFigure(value: MuscleFormat.sets(model.last7Days, locale: locale), label: "analysis.detail.week") }
                Card { WorkoutFigure(value: changeText(model.change), label: "analysis.detail.change") }
                    .accessibilityIdentifier("muscle-trend")
            }
            if model.hasTraining { recoveryCard(model.recovery) }
        }
    }

    /// Rested or not, and when.
    private func recoveryCard(_ recovery: MuscleRecovery?) -> some View {
        let now = Date()
        let state = recovery?.state(at: now) ?? .ready
        return Card {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(spacing: Spacing.sm) {
                    Text(state.titleKey).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    Spacer(minLength: Spacing.sm)
                    if let recovery, state != .ready { ReadyTime(date: recovery.readyAt, now: now) }
                }
                MeterBar(fraction: recovery?.share(at: now) ?? 1, height: 4).accessibilityHidden(true)
                Text("recovery.lens.recovery").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("muscle-recovery")
    }

    private func changeText(_ change: Double?) -> String {
        guard let change, abs(change) >= 0.5 else { return "—" }
        let value = Int(change.rounded())
        return value > 0 ? "+\(value)" : "\(value)"
    }

    /// Four weeks without a set: a chart of zeros says nothing, an exercise does.
    private func restedSection(_ model: MuscleDetailModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("muscles.detail.rested")
            Text("muscles.detail.rested.message").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if !model.suggestions.isEmpty {
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(model.suggestions) { suggestion in
                            if suggestion.id != model.suggestions.first?.id { Divider().overlay(DSColor.separator).padding(.leading, Spacing.md) }
                            NavigationLink(value: AnalysisRoute.exerciseDetail(catalogId: suggestion.id)) {
                                HStack(spacing: Spacing.md) {
                                    ExerciseThumbnail(fileName: suggestion.thumbnail, size: 56)
                                    Text(verbatim: suggestion.name).font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: Spacing.sm)
                                    Image(systemName: "chevron.right").font(DSFont.footnote.weight(.semibold))
                                        .foregroundStyle(DSColor.textTertiary).accessibilityHidden(true)
                                }
                                .padding(Spacing.md)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(RowPressStyle())
                            .accessibilityIdentifier("muscle-suggestion")
                        }
                    }
                }
            }
        }
        .screenIdentifier("muscle-rested")
    }

    // MARK: Weekly volume

    private func weeklySection(_ model: MuscleDetailModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("muscles.detail.weekly")
            Card { VStack(alignment: .leading, spacing: Spacing.md) { weeklyChart(model) } }
        }
        .screenIdentifier("muscle-weekly")
    }

    @ViewBuilder
    private func weeklyChart(_ model: MuscleDetailModel) -> some View {
        Chart(model.weeklyBars, id: \.weeksAgo) { bar in
            BarMark(x: .value("week", weekLabel(bar.weeksAgo)), y: .value("sets", bar.sets), width: .ratio(0.55))
                .foregroundStyle(bar.weeksAgo == 0 ? DSColor.accent : DSColor.accent.opacity(0.45))
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                .annotation(position: .top) {
                    Text(verbatim: MuscleFormat.sets(bar.sets, locale: locale)).font(DSFont.footnote.weight(.semibold))
                        .foregroundStyle(DSColor.textSecondary)
                }
        }
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks { _ in AxisValueLabel().font(DSFont.footnote).foregroundStyle(DSColor.textSecondary) }
        }
        .frame(height: 150)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("muscles.detail.weekly.a11y \(weeklySummary(model))"))
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text("muscles.detail.weekAxis")
            Text("muscles.detail.rule")
        }
        .font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func weekLabel(_ weeksAgo: Int) -> String {
        weeksAgo == 0 ? "0" : "−\(weeksAgo)"
    }

    private func weeklySummary(_ model: MuscleDetailModel) -> String {
        model.weeklyBars.map { MuscleFormat.sets($0.sets, locale: locale) }.joined(separator: ", ")
    }

    // MARK: Contributions

    /// The exercises behind the score, each with its own score and its share of this muscle's score.
    private func contributionsSection(_ model: MuscleDetailModel) -> some View {
        let items = model.detail?.contributions ?? []
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("muscles.detail.contributions")
            if items.isEmpty {
                Card {
                    Text("muscles.detail.noContributions").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                }
            } else {
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            if index > 0 { Divider().overlay(DSColor.separator).padding(.leading, Spacing.md) }
                            contributionRow(item, model: model)
                        }
                    }
                }
                Text("muscles.detail.shareNote").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func contributionRow(_ item: MuscleContribution, model: MuscleDetailModel) -> some View {
        NavigationLink(value: AnalysisRoute.exerciseScore(catalogId: item.exerciseId)) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(verbatim: model.name(of: item.exerciseId)).font(DSFont.subheadline.weight(.semibold))
                            .foregroundStyle(DSColor.textPrimary).multilineTextAlignment(.leading)
                        Text(LocalizedStringKey.dynamic("muscles.role.\(item.role.rawValue)"))
                            .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    }
                    Spacer(minLength: Spacing.sm)
                    Text(verbatim: "\(Int(item.score.rounded()))").font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                    Image(systemName: "chevron.right").font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textTertiary)
                        .accessibilityHidden(true)
                }
                HStack(spacing: Spacing.sm) {
                    MeterBar(fraction: item.share, height: 4)
                    Text(verbatim: item.share.formatted(.percent.precision(.fractionLength(0)).locale(locale)))
                        .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                        .frame(minWidth: 36, alignment: .trailing)
                }
            }
            .padding(Spacing.md)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func prepare() async {
        guard model == nil, let muscle = Muscle(rawValue: muscleName) else { return }
        guard let created = await container.makeMuscleDetailModel(muscle: muscle) else {
            failed = true
            return
        }
        model = created
        await created.load()
    }
}
