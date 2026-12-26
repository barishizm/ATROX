import DataKit
import DesignSystem
import SwiftUI

/// Shown right after a workout is finished (P041), as a short story: what was lifted, the records, what it did to the
/// Strength Score, what it earned. Muscles, the comparison and the optional feeling and note follow. The coach comment
/// comes last, when there is one.
struct WorkoutSummaryView: View {
    @Bindable var model: WorkoutSummaryModel
    let done: () -> Void
    /// Closes the summary and opens the diary.
    var openDiary: () -> Void = {}
    @Environment(\.locale) private var locale
    @State private var isSaving = false
    @State private var showsShare = false
    @State private var burst = 0
    @FocusState private var isWriting: Bool
    /// Status and navigation bar: the photograph starts behind them.
    @State private var topInset: CGFloat = 0
    /// What can be read in one go on a wide window.
    private static let column: CGFloat = 680

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    PhotoHero(art: model.art, topInset: topInset, opening: 190, column: Self.column - 2 * Spacing.md) { header }
                    Group {
                        lifted
                        CardioAfterWorkout(workoutId: model.workout.id) { save(then: done) }
                        ForEach(model.reachedGoals) { goal in
                            GoalReachedCard(name: goal.name, target: WeightFormat.string(kilograms: goal.targetKg, unit: model.unit, locale: locale))
                                .dsTransition(.scale(scale: 0.9).combined(with: .opacity))
                        }
                        if !model.recordRows.isEmpty { recordsSection }
                        if let change = model.scoreChange, !change.isEmpty { WorkoutScoreSection(change: change) }
                        if let reward = model.reward, let rank = model.rank, reward.gainedXP > 0 {
                            WorkoutRewardCard(change: reward, rank: rank, hasRecords: !model.recordRows.isEmpty)
                        }
                        if !model.after.isEmpty { WorkoutNextSection(after: model.after) { save(then: openDiary) } }
                        musclesSection
                        comparisonSection
                        feelingSection
                        notesSection
                        coachComment
                    }
                    .padding(.horizontal, Spacing.md)
                    .frame(maxWidth: Self.column, alignment: .leading)
                    .frame(maxWidth: .infinity)
                }
                .padding(.bottom, Spacing.xl)
            }
            .dsAnimation(DSMotion.celebrate, value: model.reachedGoals)
            .onChange(of: model.reachedGoals) { burst += 1 }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .onGeometryChange(for: CGFloat.self, of: { $0.safeAreaInsets.top }) { topInset = $0 }
            .workoutScreen()
            .overlay(alignment: .top) {
                ConfettiBurst(trigger: burst, origin: UnitPoint(x: 0.5, y: 0.45), count: 90, duration: 2.6)
                    .ignoresSafeArea()
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { if !isWriting { dock } }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if isWriting {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("common.done") { isWriting = false }.fontWeight(.semibold)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
            }
        }
        .task { await model.loadComment() }
        .task { await celebrate() }
        .sheet(isPresented: $showsShare) { ShareCardSheet(content: model.shareContent(locale: locale)) }
        #if DEBUG
        .task {
            guard DebugScreens.requested == "workout/summary-share" else { return }
            try? await Task.sleep(for: .seconds(1))
            showsShare = true
        }
        #endif
        .interactiveDismissDisabled()
        .alert("workout.error.title", isPresented: Binding(get: { model.errorKey != nil }, set: { if !$0 { model.clearError() } })) {
            Button("workout.ok", role: .cancel) {}
        } message: {
            Text(LocalizedStringKey(model.errorKey ?? "workout.error.generic"))
        }
        .accessibilityIdentifier("workout-summary")
    }

    /// The hand feels the number arrive; paper falls only for a record.
    private func celebrate() async {
        try? await Task.sleep(for: .milliseconds(1_250))
        guard !Task.isCancelled else { return }
        Haptics.play(.success)
        if !model.recordRows.isEmpty { burst += 1 }
    }

    private func save(then leave: @escaping () -> Void) {
        guard !isSaving else { return }
        isSaving = true
        Task {
            if await model.save() { leave() }
            isSaving = false
        }
    }

    private var dock: some View {
        HStack(spacing: Spacing.sm + 4) {
            SecondaryButton("share.action", systemImage: "square.and.arrow.up") { showsShare = true }
                .accessibilityIdentifier("summary-share")
            PrimaryButton("summary.done", isLoading: isSaving) { save(then: done) }
            .accessibilityIdentifier("summary-done")
        }
        // A bar with two short words side by side: they grow up to a point and never break in the middle.
        .lineLimit(1).minimumScaleFactor(0.6)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, Spacing.md)
        .frame(maxWidth: Self.column).frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.sm + 4)
        .background(alignment: .top) {
            DSColor.background.ignoresSafeArea()
                .overlay(alignment: .top) { Rectangle().fill(DSColor.separator).frame(height: 1) }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            TextField(text: $model.name, prompt: Text("summary.name.placeholder").foregroundStyle(DSColor.textSecondary)) {
                Text("summary.name.placeholder")
            }
            .font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
            .focused($isWriting).submitLabel(.done)
            .textLimit(TextLimit.name, $model.name)
            .frame(minHeight: HitTarget.minimum)
            .accessibilityIdentifier("summary-name")
            Text("summary.headline")
                .dsHero(.title).foregroundStyle(DSColor.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
        }
    }

    /// The total as the picture of the workout, and the other three figures in one line under it.
    private var lifted: some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                CountUpText(to: model.total, duration: 1.0, delay: 0.25) { model.totalText($0) }
                    .dsHero(.stage).foregroundStyle(DSColor.accent)
                    .lineLimit(1).minimumScaleFactor(0.4)
                    .padding(.bottom, Spacing.sm + 4)  // room for the comma of 3,351
                    .accessibilityIdentifier("summary-total")
                Text(model.liftsWeight ? "summary.lifted" : "summary.reps.done").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                if let same = model.sameWeight {
                    Text(same.text).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                }
            }
            AdaptiveRow(spacing: Spacing.md) {
                figure(model.durationText, "summary.duration")
                figure("\(model.summary.setCount)", "summary.sets")
                figure("\(model.summary.exerciseCount)", "summary.exercises")
            }
        }
    }

    private func figure(_ value: String, _ label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Rectangle().fill(DSColor.separator).frame(height: 1).padding(.bottom, Spacing.xs)
            Text(verbatim: value).font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary).lineLimit(1).minimumScaleFactor(0.5)
            Text(label).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var recordsSection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("summary.records")
            VStack(spacing: 0) {
                ForEach(model.recordRows) { row in
                    HStack(spacing: Spacing.sm) {
                        Image(systemName: "trophy.fill").foregroundStyle(DSColor.highlight).accessibilityHidden(true)
                            .symbolEffect(.bounce.up, options: .nonRepeating, value: model.recordRows.count)
                        AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(verbatim: row.exercise).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                                Text(ActiveWorkoutView.recordName(row.kind))
                                    .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Text(verbatim: row.valueText).font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
                        }
                        RecordShareButton(exercise: row.exercise, kind: row.kind, value: row.valueText)
                    }
                    .padding(.vertical, Spacing.sm)
                    .overlay(alignment: .bottom) { WorkoutHairline() }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .accessibilityIdentifier("summary-records")
    }

    private var musclesSection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("summary.muscles")
            if model.muscleIntensities.isEmpty {
                Text("summary.muscles.empty").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            } else {
                Card {
                    AnatomyFigureView(intensities: model.muscleIntensities)
                        .frame(height: 320)
                        .frame(maxWidth: .infinity)
                        .background { StageLight() }
                }
            }
        }
    }

    private var comparisonSection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("summary.comparison")
            if let change = model.volumeChange, let comparison = model.summary.comparison {
                Card { VStack(alignment: .leading, spacing: Spacing.xs) {
                    Label(change.text, systemImage: icon(change.direction))
                        .font(DSFont.numericLarge).foregroundStyle(color(change.direction))
                    Text("summary.comparison.since \(comparison.previousDate.formatted(date: .abbreviated, time: .omitted))")
                        .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    Text("summary.comparison.sets \(signed(comparison.setDelta))")
                        .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                } }
            } else {
                Text("summary.comparison.first").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            }
        }
        .accessibilityIdentifier("summary-comparison")
    }

    private func signed(_ value: Int) -> String { value == 0 ? "0" : (value > 0 ? "+" : "−") + "\(abs(value))" }

    private var feelingSection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("summary.feeling")
            HStack(spacing: Spacing.sm) {
                ForEach(1...5, id: \.self) { value in
                    Button {
                        model.rating = model.rating == value ? nil : value
                    } label: {
                        Image(systemName: (model.rating ?? 0) >= value ? "star.fill" : "star")
                            .font(DSFont.icon(.large, weight: .regular))
                            .foregroundStyle((model.rating ?? 0) >= value ? DSColor.accent : DSColor.textTertiary)
                            .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                    }
                    .accessibilityLabel("summary.feeling.value \(value)")
                    .accessibilityIdentifier("summary-feeling-\(value)")
                }
            }
            // Five stars are one line; larger they are wider than the phone.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
    }

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            WorkoutSectionTitle("summary.notes")
            TextField(text: $model.notes, prompt: Text("summary.notes.placeholder").foregroundStyle(DSColor.textSecondary), axis: .vertical) {
                Text("summary.notes.placeholder")
            }
                .font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                .lineLimit(3...6)
                .textLimit(TextLimit.workoutNotes, $model.notes)
                .padding(Spacing.md)
                .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
                .focused($isWriting)
                .accessibilityIdentifier("summary-notes")
        }
    }

    @ViewBuilder private var coachComment: some View {
        switch model.comment {
        case .hidden:
            EmptyView()
        case .loading:
            Card {
                Text(verbatim: "Placeholder comment text that stands in while the coach writes, spanning two lines.")
                    .font(DSFont.subheadline).redacted(reason: .placeholder)
            }
            .accessibilityIdentifier("summary-coach-loading")
        case .ready(let comment):
            Card {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Label("summary.coach.title", systemImage: "bubble.left.and.text.bubble.right")
                        .dsLabel()
                    Text(verbatim: comment.text).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                    if comment.onDevice {
                        Label("summary.coach.onDevice", systemImage: "iphone")
                            .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("summary-coach-comment")
        }
    }

    private func icon(_ direction: ChangeDirection) -> String {
        switch direction {
        case .up: "arrow.up.right"
        case .down: "arrow.down.right"
        case .flat: "arrow.right"
        }
    }

    private func color(_ direction: ChangeDirection) -> Color {
        switch direction {
        case .up: DSColor.success
        case .down: DSColor.warning
        case .flat: DSColor.textSecondary
        }
    }
}
