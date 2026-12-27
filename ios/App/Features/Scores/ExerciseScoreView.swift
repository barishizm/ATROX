import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// Full-screen exercise score (P065): number, crowd of one hundred + sentence, the weight every level takes, group switcher, confidence
/// with reasons, next-level target and the set behind the score.
struct ExerciseScoreView: View {
    let exerciseID: String
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @State private var model: ExerciseScoreModel?
    @State private var center: ScoreCenter?
    @State private var unavailable = false
    @State private var showsReasons = false
    @State private var lockedFeature: ProFeature?
    @State private var goals: GoalsModel?
    @State private var editsGoal = false
    @State private var addsWeight = false

    var body: some View {
        Group {
            if let model {
                content(model)
            } else if unavailable {
                ErrorState(message: "scorescreen.error") { Task { await prepare() } }
            } else {
                LoadingState()
            }
        }
        .workoutScreen()
        .navigationTitle("scorescreen.title")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            DSToolbarItem(placement: .topBarTrailing) { ShareCardButton(content: model?.shareContent).labelStyle(.iconOnly) }
        }
        .howItWorksButton()
        .sheet(item: $lockedFeature) { feature in PaywallSheet(feature: feature) }
        .task { await prepare() }
        .onChange(of: container.dataRevision) { Task { await model?.load() } }
        // Opened before the scores were there, the page would stay without its goal button.
        .onChange(of: goals?.overview) { Task { await goals?.load() } }
        .screenIdentifier("exercise-score-root")
    }

    @ViewBuilder
    private func content(_ model: ExerciseScoreModel) -> some View {
        switch model.state {
        case .loading: LoadingState()
        case .failed: ErrorState(message: "scorescreen.error") { Task { await model.load() } }
        case .unavailable(let reason): unavailableState(reason)
        case .ready(let insight): ready(model, insight)
        }
    }

    // MARK: Ready

    private func ready(_ model: ExerciseScoreModel, _ insight: ExerciseInsight) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                if !model.name.isEmpty {
                    Text(verbatim: model.name).font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                }
                groupPicker(model)
                if let notice = center?.modelChange { modelChangeCard(notice) }
                if let score = model.score {
                    hero(model, score: score)
                    if !model.ladder.isEmpty { levelsSection(model) }
                    confidenceSection(model)
                    if let target = model.target { targetSection(target) }
                    if let goals, goals.isScored(exerciseID) { goalButton(goals) }
                    if model.target == nil, model.percentile != nil { topLevelNote }
                    if let basis = model.basisText { basisSection(basis) }
                    if center?.showsBodyweightReminder == true { bodyweightCard }
                } else {
                    emptyState(insight)
                }
            }
            .padding(Spacing.md)
        }
    }

    private func groupPicker(_ model: ExerciseScoreModel) -> some View {
        let isPro = container.purchases.isPro
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            groupPickerControl(model, isPro: isPro)
            if !isPro {
                Label("gate.groups.hint", systemImage: "lock.fill").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
        }
    }

    private func groupPickerControl(_ model: ExerciseScoreModel, isPro: Bool) -> some View {
        CapsulePicker(items: ReferenceGroup.allCases, selection: Binding(get: { ReferenceGroup(model.population) }, set: { group in
            // A Pro-only reference group opens the paywall instead of switching (P091).
            if FeatureGate.isLocked(population: group.population, isPro: isPro) {
                lockedFeature = .allReferenceGroups
            } else {
                Task { await model.select(group.population) }
            }
        }), title: \.title) { "score-group-\($0.rawValue)" }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("score-group-picker")
    }

    private func hero(_ model: ExerciseScoreModel, score: Double) -> some View {
        let level = ScoreLevel(score: score)
        return VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(alignment: .lastTextBaseline, spacing: Spacing.sm) {
                Text(verbatim: "\(Int(score.rounded()))").dsHero(.stage).foregroundStyle(DSColor.textPrimary)
                    .contentTransition(.numericText())
                Text(verbatim: level.localizedName(locale: locale)).font(DSFont.title).foregroundStyle(DSColor.level(level))
            }
            .accessibilityHidden(true)
            PopulationField(score: score).background { StageLight() }
            if let percentile = model.percentile {
                sentence(model, percentile: percentile)
                    .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("score-sentence")
            }
            if let tenths = model.generalTenths {
                Label("scorescreen.general.tenths \(tenths)", systemImage: "person.3.fill")
                    .font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("score-general")
            }
        }
    }

    @ViewBuilder
    private func sentence(_ model: ExerciseScoreModel, percentile: Int) -> some View {
        let suffix = model.sentenceSuffix
        switch model.sentenceKey {
        case "general": Text("scorescreen.sentence.general \(percentile) \(suffix)")
        case "competitor": Text("scorescreen.sentence.competitor \(percentile) \(suffix)")
        default: Text("scorescreen.sentence.gym \(percentile) \(suffix)")
        }
    }

    // MARK: Levels

    /// What every level takes, heaviest first, with the user's own estimate where it falls.
    private func levelsSection(_ model: ExerciseScoreModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("scorescreen.levels")
            Card {
                VStack(spacing: 0) {
                    ForEach(model.ladder) { rung in
                        switch rung {
                        case .level(let level, let weight): levelRow(level, weight: weight)
                        case .you(let weight): youRow(weight)
                        }
                    }
                }
            }
            Text("scorescreen.levels.note").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .screenIdentifier("score-levels")
    }

    private func levelRow(_ level: ScoreLevel, weight: String) -> some View {
        HStack(spacing: Spacing.sm) {
            Circle().fill(DSColor.levelFill(level)).frame(width: 8, height: 8).accessibilityHidden(true)
            AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                Text(verbatim: level.localizedName(locale: locale)).font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: weight).font(DSFont.numericMedium).foregroundStyle(DSColor.textSecondary).lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .frame(minHeight: HitTarget.minimum)
        .overlay(alignment: .bottom) { WorkoutHairline() }
        .accessibilityElement(children: .combine)
    }

    private func youRow(_ weight: String) -> some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "arrowtriangle.right.fill").font(DSFont.icon(.tiny, weight: .regular)).foregroundStyle(DSColor.textPrimary)
                .frame(width: 8).accessibilityHidden(true)
            Text("scorescreen.distribution.you").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            Spacer(minLength: Spacing.sm)
            Text(verbatim: weight).font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary).lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(minHeight: HitTarget.button)
        .overlay(alignment: .bottom) { WorkoutHairline() }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("score-levels-you")
    }

    // MARK: Confidence

    private func confidenceSection(_ model: ExerciseScoreModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Button {
                showsReasons.toggle()
            } label: {
                HStack(spacing: Spacing.sm) {
                    Image(systemName: "checkmark.seal").accessibilityHidden(true)
                    Text(LocalizedStringKey.dynamic("scorescreen.confidence.\(model.confidence?.rawValue ?? "low")"))
                    Spacer()
                    if !model.reasons.isEmpty {
                        Image(systemName: showsReasons ? "chevron.up" : "chevron.down").accessibilityHidden(true)
                    }
                }
                .font(DSFont.subheadline.weight(.semibold))
                .foregroundStyle(confidenceColor(model.confidence))
                .padding(Spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            }
            .buttonStyle(.plain)
            // Not `disabled`: that would grey out the text, which still says something.
            .allowsHitTesting(!model.reasons.isEmpty)
            .accessibilityIdentifier("score-confidence")
            if showsReasons {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    ForEach(model.reasons, id: \.self) { reason in
                        Label(LocalizedStringKey.dynamic("scorescreen.reason.\(reason.rawValue)"), systemImage: "info.circle")
                            .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    }
                }
                .accessibilityIdentifier("score-confidence-reasons")
            }
        }
    }

    private func confidenceColor(_ confidence: ScoreConfidence?) -> Color {
        switch confidence {
        case .high: DSColor.success
        case .medium: DSColor.warning
        default: DSColor.textSecondary
        }
    }

    // MARK: Next level, basis

    private func targetSection(_ target: ExerciseScoreModel.Target) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("scorescreen.next")
            Card {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    Text("scorescreen.next.level \(target.level.localizedName(locale: locale)) \(target.minScore)")
                        .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                    Text("scorescreen.next.e1rm \(target.e1rmText) \(target.gapText)")
                        .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    Text("scorescreen.next.loads").dsLabel()
                    HStack(spacing: Spacing.sm) {
                        ForEach(target.loads, id: \.self) { load in
                            Text(verbatim: load).font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                                .background(DSColor.surfaceRaised, in: Capsule())
                        }
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("score-next-level")
        }
    }

    private func goalButton(_ goals: GoalsModel) -> some View {
        let id = ScoreCalculator.scoringId(exerciseID)
        let isSet = goals.store.goal(for: id) != nil
        return WorkoutQuietButton(title: isSet ? "goal.change" : "goal.set", systemImage: "flag.checkered") { editsGoal = true }
            .disabled(!goals.store.canAdd(id))
            .sheet(isPresented: $editsGoal) { LiftGoalSheet(model: goals, exerciseId: id) }
            .accessibilityIdentifier("score-goal")
    }

    private var topLevelNote: some View {
        Card { Text("scorescreen.next.top").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary) }
    }

    private func basisSection(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("scorescreen.basis")
            Card { Text(verbatim: text).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary) }
                .accessibilityIdentifier("score-basis")
        }
    }

    // MARK: Cards

    private func modelChangeCard(_ change: ModelUpdater.Change) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Label("scorescreen.modelchange.title", systemImage: "arrow.triangle.2.circlepath")
                    .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                Text("scorescreen.modelchange.message \(change.from) \(change.to)")
                    .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                Button("scorescreen.modelchange.ok") { center?.acknowledgeModelChange() }
                    .font(DSFont.subheadline.weight(.semibold))
            }
        }
        .accessibilityIdentifier("score-model-change")
    }

    private var bodyweightCard: some View {
        Card {
            Label("scorescreen.bodyweight.reminder", systemImage: "scalemass")
                .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
        }
        .accessibilityIdentifier("score-bodyweight-reminder")
    }

    // MARK: Empty

    private func emptyState(_ insight: ExerciseInsight) -> some View {
        let key: String = switch insight.notScorable {
        case .notInModel: "notInModel"
        case .noStrength: "noStrength"
        default: "noData"
        }
        return MascotState(
            pose: insight.notScorable == .noData ? .flex : .cool, title: LocalizedStringKey.dynamic("scorescreen.empty.\(key).title"),
            message: LocalizedStringKey.dynamic("scorescreen.empty.\(key).message")
        ) {
            if key == "noData" { AddSetButton(exerciseID: exerciseID) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("score-empty")
    }

    private func unavailableState(_ reason: ScoreUnavailable) -> some View {
        let key: String = switch reason {
        case .noProfile: "noProfile"
        case .noBodyweight: "noBodyweight"
        case .noModel: "noModel"
        }
        return VStack(spacing: Spacing.lg) {
            EmptyState(
                systemImage: "person.crop.circle.badge.questionmark", title: LocalizedStringKey.dynamic("scorescreen.unavailable.\(key).title"),
                message: LocalizedStringKey.dynamic("scorescreen.unavailable.\(key).message")
            )
            if reason == .noBodyweight {
                PrimaryButton("measurements.add", systemImage: "plus") { addsWeight = true }
                    .padding(.horizontal, Spacing.lg).accessibilityIdentifier("score-add-weight")
                    .sheet(isPresented: $addsWeight) { NavigationStack { AnalysisMeasurementsView(adding: true) } }
            }
        }
    }

    // MARK: Loading

    private func prepare() async {
        guard model == nil else { return }
        guard let context = await container.makeHistoryContext(), let service = container.scoreService else {
            unavailable = true
            return
        }
        let userId = context.userId
        let id = exerciseID
        let created = ExerciseScoreModel(
            exerciseID: id, userId: userId, service: service, population: await service.preferredPopulation(userId: userId),
            unit: context.unit, locale: context.locale, languageCode: context.languageCode,
            name: { await context.loadNames()[id] ?? "" }
        )
        center = await container.scoreCenter()
        model = created
        await created.load()
        goals = await container.makeGoalsModel()
    }
}

/// The three crowds a score can be read against, for the picker.
private enum ReferenceGroup: String, CaseIterable, Identifiable {
    case gym, general, competitor
    var id: String { rawValue }

    init(_ population: ReferencePopulation) {
        self = switch population {
        case .gym: .gym
        case .general: .general
        case .competitor: .competitor
        }
    }

    var population: ReferencePopulation {
        switch self {
        case .gym: .gym
        case .general: .general
        case .competitor: .competitor
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .gym: "scorescreen.group.gym"
        case .general: "scorescreen.group.general"
        case .competitor: "scorescreen.group.competitor"
        }
    }
}
