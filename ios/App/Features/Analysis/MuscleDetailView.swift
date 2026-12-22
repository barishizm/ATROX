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
            if let model {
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
        .screenIdentifier("muscle-detail-root")
    }

    private func content(_ model: MuscleDetailModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                hero(model)
                weeklySection(model)
                contributionsSection(model)
            }
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.sm)
            .padding(.bottom, Spacing.xl)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: Score

    /// The score beside the muscle on the body, and the two figures that move it: this week's sets and the
    /// four-week change.
    private func hero(_ model: MuscleDetailModel) -> some View {
        Card {
            VStack(spacing: Spacing.md) {
                HStack(alignment: .center, spacing: Spacing.md) {
                    if let score = model.score {
                        let level = ScoreLevel(score: score)
                        VStack(alignment: .leading, spacing: Spacing.xs) {
                            Text(verbatim: "\(Int(score.rounded()))").dsHero(size: 72).foregroundStyle(DSColor.textPrimary)
                                .contentTransition(.numericText())
                            Text(verbatim: level.localizedName(locale: locale)).font(DSFont.headline).foregroundStyle(DSColor.level(level))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                    } else {
                        Text("muscles.detail.noScore").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    MuscleMapView(primary: [model.muscle], style: .default)
                        .background { StageLight() }
                        .frame(maxWidth: 150, maxHeight: 160)
                        .accessibilityHidden(true)
                }
                if let score = model.score { PopulationField(score: score) }
                Divider().overlay(DSColor.separator)
                HStack(alignment: .top) {
                    WorkoutFigure(value: MuscleFormat.sets(model.last7Days, locale: locale), label: "analysis.detail.week")
                    Spacer(minLength: Spacing.sm)
                    WorkoutFigure(value: changeText(model.change), label: "analysis.detail.change", alignment: .trailing)
                        .accessibilityIdentifier("muscle-trend")
                }
            }
        }
    }

    private func changeText(_ change: Double?) -> String {
        guard let change, abs(change) >= 0.5 else { return "—" }
        let value = Int(change.rounded())
        return value > 0 ? "+\(value)" : "\(value)"
    }

    // MARK: Weekly volume

    private func weeklySection(_ model: MuscleDetailModel) -> some View {
        AnalysisCard("muscles.detail.weekly", identifier: "muscle-weekly") {
            Chart(model.weeklyBars, id: \.weeksAgo) { bar in
                BarMark(x: .value("week", weekLabel(bar.weeksAgo)), y: .value("sets", bar.sets), width: .ratio(0.55))
                    .foregroundStyle(bar.weeksAgo == 0 ? DSColor.accent : DSColor.accent.opacity(0.45))
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .annotation(position: .top) {
                        Text(verbatim: MuscleFormat.sets(bar.sets, locale: locale)).font(DSFont.caption.weight(.semibold))
                            .foregroundStyle(DSColor.textSecondary)
                    }
            }
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks { _ in AxisValueLabel().font(DSFont.caption).foregroundStyle(DSColor.textSecondary) }
            }
            .frame(height: 150)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("muscles.detail.weekly.a11y \(weeklySummary(model))"))
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("muscles.detail.weekAxis")
                Text("muscles.detail.rule")
            }
            .font(DSFont.caption).foregroundStyle(DSColor.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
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
            WorkoutSectionTitle("muscles.detail.contributions").padding(.horizontal, Spacing.xs)
            if items.isEmpty {
                Card {
                    Text("muscles.detail.noContributions").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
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
                Text("muscles.detail.shareNote").font(DSFont.caption).foregroundStyle(DSColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Spacing.xs)
            }
        }
    }

    private func contributionRow(_ item: MuscleContribution, model: MuscleDetailModel) -> some View {
        NavigationLink(value: AnalysisRoute.exerciseScore(catalogId: item.exerciseId)) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    VStack(alignment: .leading, spacing: Spacing.xxs) {
                        Text(verbatim: model.name(of: item.exerciseId)).font(DSFont.callout.weight(.semibold))
                            .foregroundStyle(DSColor.textPrimary).multilineTextAlignment(.leading)
                        Text(LocalizedStringKey.dynamic("muscles.role.\(item.role.rawValue)"))
                            .font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                    }
                    Spacer(minLength: Spacing.sm)
                    Text(verbatim: "\(Int(item.score.rounded()))").font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                    Image(systemName: "chevron.right").font(DSFont.caption.weight(.semibold)).foregroundStyle(DSColor.textTertiary)
                        .accessibilityHidden(true)
                }
                HStack(spacing: Spacing.sm) {
                    MeterBar(fraction: item.share, height: 4)
                    Text(verbatim: item.share.formatted(.percent.precision(.fractionLength(0)).locale(locale)))
                        .font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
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
