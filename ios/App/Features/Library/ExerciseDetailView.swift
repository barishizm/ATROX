import DataKit
import DesignSystem
import SwiftUI

/// Exercise detail (P031): start/end image loop, muscle map, tags, steps, the user's own data (empty until phase 6)
/// and a note on how the exercise is scored.
struct ExerciseDetailView: View {
    let exerciseID: String
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var model: ExerciseDetailModel?
    @State private var editing: CustomExerciseFormModel?
    @State private var confirmDelete = false
    @State private var deleteFailed = false
    @State private var unavailable = false
    @State private var history: ExerciseHistoryModel?
    @State private var scoreText: String?
    /// Status and navigation bar: the picture starts behind them.
    @State private var topInset: CGFloat = 0
    @State private var isUnderBars = true
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isWide) private var isWide
    /// On wide windows the picture keeps to the column and the bar's buttons stand beside it.
    private var hasPhotoBehindBars: Bool { isUnderBars && !isWide }

    var body: some View {
        Group {
            if let model {
                content(model)
            } else if unavailable {
                ErrorState(message: "exercise.detail.error.load") { Task { await prepare() } }
            } else {
                LoadingState()
            }
        }
        .workoutScreen()
        .navigationTitle("exercise.detail.title")
        .toolbar(removing: .title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await prepare() }
        .onChange(of: container.dataRevision) { Task { await reloadNumbers() } }
        .screenIdentifier("exercise-detail-root")
    }

    @ViewBuilder
    private func content(_ model: ExerciseDetailModel) -> some View {
        switch model.state {
        case .loading: LoadingState()
        case .failed: ErrorState(message: "exercise.detail.error.load") { Task { await model.load() } }
        case .missing:
            EmptyState(systemImage: "questionmark.circle", title: "exercise.detail.missing.title",
                       message: "exercise.detail.missing.message")
        case .loaded(let detail): loaded(detail, model: model)
        }
    }

    private func loaded(_ detail: ExerciseDetail, model: ExerciseDetailModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                if detail.frames.isEmpty {
                    PhotoHero(art: TrainingArt.ranking(load: [(detail.primaryMuscles, 1)])[0], topInset: topInset) { header(detail, model: model) }
                } else {
                    pictureHero(detail, model: model)
                }
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    // Someone who trains it opens the page for their numbers; someone who does not, for how it is done.
                    let isTrained = history?.isEmpty == false
                    if isTrained { yourDataSection }
                    musclesSection(detail)
                    instructionsSection(detail, model: model)
                    if !isTrained { yourDataSection }
                    if let note = detail.scoreNote { scoreNote(note) }
                }
                .padding(.horizontal, Spacing.md)
            }
            .padding(.bottom, Spacing.lg)
        }
        .scrollIndicators(.hidden)
        .onGeometryChange(for: CGFloat.self, of: { $0.safeAreaInsets.top }) { topInset = $0 }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    let name = detail.name(languageCode: model.languageCode)
                    container.askCoach(LocalizedText.string("coach.ask.exercise %@", locale: locale, name))
                } label: {
                    Image(systemName: "bubble.left.and.text.bubble.right")
                        .foregroundStyle(hasPhotoBehindBars ? .white : DSColor.accent)
                }
                .accessibilityLabel("coach.ask.accessibility")
                .accessibilityIdentifier("exercise-ask-coach")
            }
            .sharedBackgroundVisibility(.hidden)
            if model.canManage {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("exercise.detail.edit", systemImage: "pencil") { Task { await startEditing(model) } }
                        Button("exercise.detail.delete", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    } label: {
                        Image(systemName: "ellipsis.circle").foregroundStyle(hasPhotoBehindBars ? .white : DSColor.accent)
                    }
                    .confirmationDialog("exercise.detail.delete.title", isPresented: $confirmDelete, titleVisibility: .visible) {
                        Button("exercise.detail.delete", role: .destructive) {
                            Task {
                                if await model.delete() { dismiss() } else { deleteFailed = true }
                            }
                        }
                    } message: {
                        Text("exercise.detail.delete.message")
                    }
                    .accessibilityLabel("exercise.detail.menu")
                    .accessibilityIdentifier("exercise-detail-menu")
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .alert("exercise.detail.delete.failed", isPresented: $deleteFailed) {
            Button("library.filter.done", role: .cancel) {}
        }
        .sheet(item: $editing) { form in
            CustomExerciseFormView(model: form) { _ in
                editing = nil
                Task { await model.load() }
            }
        }
    }

    /// The start and end picture of the exercise from edge to edge, its name on the dark lower part.
    private func pictureHero(_ detail: ExerciseDetail, model: ExerciseDetailModel) -> some View {
        header(detail, model: model)
            .padding(.horizontal, Spacing.md)
            .padding(.top, 216)
            .padding(.bottom, Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .top) {
                ZStack(alignment: .top) {
                    Color.black
                    ExerciseImageCarousel(frames: detail.frames, heroHeight: topInset + 256)
                }
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: Radius.xl, bottomTrailingRadius: Radius.xl, style: .continuous))
                .padding(.top, -topInset)
            }
            .environment(\.colorScheme, .dark)
            .onGeometryChange(for: Bool.self, of: { [topInset] in $0.frame(in: .global).maxY > topInset }, action: { isUnderBars = $0 })
            .barsOnPhoto(hasPhotoBehindBars)
    }

    private func header(_ detail: ExerciseDetail, model: ExerciseDetailModel) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(verbatim: detail.name(languageCode: model.languageCode))
                .dsHero(.title).foregroundStyle(DSColor.textPrimary)
                .lineLimit(3).minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            FlowTags {
                if detail.isCustom { TagChip("exercise.detail.custom", systemImage: "person.fill", style: .accent) }
                TagChip(equipmentKey(detail.equipment), systemImage: "dumbbell")
                if let mechanic = detail.mechanic { TagChip(LocalizedStringKey.dynamic("exercise.mechanic.\(mechanic)")) }
                TagChip(LocalizedStringKey.dynamic("exercise.level.\(detail.level)"), systemImage: "chart.bar")
                if detail.isUnilateral { TagChip("exercise.detail.unilateral") }
                if let load = detail.scoring.loadConvention {
                    TagChip(LocalizedStringKey.dynamic("exercise.load.\(load)"), systemImage: "scalemass")
                }
            }
        }
    }

    private func musclesSection(_ detail: ExerciseDetail) -> some View {
        let primary = detail.primaryMuscles.compactMap(Muscle.init(rawValue:))
        let secondary = detail.secondaryMuscles.compactMap(Muscle.init(rawValue:))
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("exercise.detail.muscles")
            Card {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    AnatomyFigureView(intensities: MuscleIntensities.exercise(primary: primary, secondary: secondary))
                        .frame(maxWidth: .infinity)
                        .frame(height: 320)
                        .background { StageLight() }
                    legend("exercise.detail.muscles.primary", muscles: primary, tint: DSColor.accent)
                    if !secondary.isEmpty {
                        legend("exercise.detail.muscles.secondary", muscles: secondary, tint: DSColor.accent.opacity(0.45))
                    }
                }
            }
        }
    }

    private func legend(_ title: LocalizedStringKey, muscles: [Muscle], tint: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Circle().fill(tint).frame(width: 10, height: 10).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                Text(verbatim: muscles.map { $0.localizedName(locale: locale) }.joined(separator: ", "))
                    .font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func instructionsSection(_ detail: ExerciseDetail, model: ExerciseDetailModel) -> some View {
        let steps = detail.instructions(languageCode: model.languageCode)
        return VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("exercise.detail.instructions")
            if steps.isEmpty {
                Text("exercise.detail.instructions.empty").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            } else {
                Card {
                    VStack(alignment: .leading, spacing: Spacing.md) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { offset, step in
                            HStack(alignment: .firstTextBaseline, spacing: Spacing.md) {
                                Text(verbatim: "\(offset + 1)")
                                    .font(DSFont.numericLarge).foregroundStyle(DSColor.accent)
                                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                                    .frame(minWidth: 24, alignment: .leading)
                                    .accessibilityHidden(true)
                                Text(verbatim: step).font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
        }
    }

    /// The user's own numbers for this exercise from the workout history (P042); the score arrives with phase 6.
    private var yourDataSection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("exercise.detail.yourData")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.sm), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: Spacing.sm) {
                stat("exercise.detail.score", scoreText)
                stat("exercise.detail.bestSet", history?.heaviestText)
                if history?.progress.isBodyweightOnly == true {
                    stat("exprogress.tab.totalReps", history.map { "\($0.progress.points.reduce(0) { $0 + $1.totalReps })" })
                } else {
                    stat("exercise.detail.e1rm", history?.bestE1rmText)
                }
                stat("exercise.detail.lastPerformed", history?.progress.lastDate.map { $0.formatted(.dateTime.day().month(.abbreviated)) })
            }
            NavigationLink {
                ExerciseScoreView(exerciseID: exerciseID)
            } label: {
                WorkoutQuietLabel(title: "scorescreen.open", systemImage: "gauge.with.dots.needle.67percent")
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityIdentifier("open-exercise-score")
            if history?.isEmpty == false {
                WorkoutLink(route: .exerciseHistory(id: exerciseID)) {
                    WorkoutQuietLabel(title: "exercisehistory.open", systemImage: "chart.xyaxis.line")
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityIdentifier("open-exercise-history")
            } else {
                Text("exercise.detail.yourData.empty").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                AddSetButton(exerciseID: exerciseID)
            }
        }
        .screenIdentifier("exercise-your-data")
    }

    private func stat(_ title: LocalizedStringKey, _ value: String?) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(verbatim: value ?? "—").font(DSFont.numericLarge)
                    .foregroundStyle(value == nil ? DSColor.textTertiary : DSColor.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(title).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func scoreNote(_ note: ScoreNote) -> some View {
        Card {
            HStack(alignment: .top, spacing: Spacing.md) {
                Image(systemName: note == .notScored ? "minus.circle" : "info.circle")
                    .foregroundStyle(DSColor.textSecondary).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("exercise.scorenote.title").font(DSFont.subheadline.weight(.semibold))
                        .foregroundStyle(DSColor.textPrimary)
                    Text(LocalizedStringKey.dynamic("exercise.scorenote.\(note.rawValue)"))
                        .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("exercise-score-note")
    }

    private func startEditing(_ model: ExerciseDetailModel) async {
        guard let userId = model.userId, let snapshot = await model.customSnapshot() else { return }
        editing = CustomExerciseFormModel(userId: userId, repository: model.customRepository, editing: snapshot)
    }

    private func prepare() async {
        guard model == nil else { return }
        guard let created = await container.makeExerciseDetailModel(id: exerciseID) else {
            unavailable = true
            return
        }
        unavailable = false
        created.languageCode = locale.language.languageCode?.identifier == "tr" ? "tr" : "en"
        // The history decides the order of the page, so it is read before anything is drawn.
        await created.load()
        if let context = await container.makeHistoryContext() {
            let data = ExerciseHistoryModel(ref: ActiveWorkoutView.ref(exerciseID), context: context)
            await data.load()
            history = data
        }
        model = created
        await loadScore()
    }

    /// A set logged elsewhere while the page stayed open behind it.
    private func reloadNumbers() async {
        guard model != nil else { return }
        if let history {
            await history.load()
        } else if let context = await container.makeHistoryContext() {
            let data = ExerciseHistoryModel(ref: ActiveWorkoutView.ref(exerciseID), context: context)
            await data.load()
            history = data
        }
        await loadScore()
    }

    /// The score shown in "Your data": the preferred reference group's, straight from the history.
    private func loadScore() async {
        guard let service = container.scoreService, let user = await container.currentUser() else { return }
        let group = await service.preferredPopulation(userId: user.id)
        let evaluation = await service.evaluation(userId: user.id, exerciseId: exerciseID, population: group)
        scoreText = evaluation.map { Int($0.score.score.rounded()).formatted() }
    }
}

extension CustomExerciseFormModel: Identifiable {
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}

/// Wrapping row of tags.
private struct FlowTags<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        FlowLayout(spacing: Spacing.sm) { content }
    }
}
