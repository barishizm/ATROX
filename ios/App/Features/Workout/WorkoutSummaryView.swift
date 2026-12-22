import DataKit
import DesignSystem
import SwiftUI

/// Shown right after a workout is finished (P041): duration, volume, sets, muscles, records, comparison with the
/// last similar workout, and an optional name, note and feeling. The coach comment comes last, when there is one.
struct WorkoutSummaryView: View {
    @Bindable var model: WorkoutSummaryModel
    let done: () -> Void
    @State private var isSaving = false
    /// Status and navigation bar: the photograph starts behind them.
    @State private var topInset: CGFloat = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.xl) {
                    PhotoHero(art: model.art, topInset: topInset, opening: 220) { header }
                    Group {
                    stats
                    if let reward = model.reward, let rank = model.rank, reward.gainedXP > 0 {
                        WorkoutRewardCard(change: reward, rank: rank, hasRecords: !model.recordRows.isEmpty)
                    }
                    if !model.recordRows.isEmpty { recordsSection }
                    musclesSection
                    comparisonSection
                    feelingSection
                    notesSection
                    coachComment
                    }
                    .padding(.horizontal, Spacing.md)
                }
                .padding(.bottom, Spacing.xl)
            }
            .scrollIndicators(.hidden)
            .onGeometryChange(for: CGFloat.self, of: { $0.safeAreaInsets.top }) { topInset = $0 }
            .workoutScreen()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("summary.done") {
                        isSaving = true
                        Task {
                            if await model.save() { done() }
                            isSaving = false
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(isSaving)
                    .accessibilityIdentifier("summary-done")
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .task { await model.loadComment() }
        .interactiveDismissDisabled()
        .alert("workout.error.title", isPresented: Binding(get: { model.errorKey != nil }, set: { if !$0 { model.clearError() } })) {
            Button("workout.ok", role: .cancel) {}
        } message: {
            Text(LocalizedStringKey(model.errorKey ?? "workout.error.generic"))
        }
        .accessibilityIdentifier("workout-summary")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("summary.headline")
                .dsHero(size: 56, weight: .black).foregroundStyle(DSColor.textPrimary)
                .lineLimit(2).minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            TextField(text: $model.name, prompt: Text("summary.name.placeholder").foregroundStyle(DSColor.textSecondary)) {
                Text("summary.name.placeholder")
            }
                .font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                .frame(minHeight: HitTarget.button)
                .overlay(alignment: .bottom) { Color.white.opacity(0.25).frame(height: 1).accessibilityHidden(true) }
                .accessibilityIdentifier("summary-name")
        }
    }

    /// Four figures as tiles, large enough to be the picture of the workout.
    private var stats: some View {
        Grid(horizontalSpacing: Spacing.sm + 4, verticalSpacing: Spacing.sm + 4) {
            GridRow {
                figure(model.durationText, "summary.duration", icon: "stopwatch.fill", tint: DSColor.accent)
                if model.summary.totalVolumeKg > 0 {
                    figure("\(model.volumeText) \(model.unit.symbol)", "summary.volume", icon: "scalemass.fill", tint: DSColor.highlight)
                } else {
                    figure("\(model.summary.repetitions)", "summary.reps", icon: "repeat", tint: DSColor.highlight)
                }
            }
            GridRow {
                figure("\(model.summary.setCount)", "summary.sets", icon: "square.stack.3d.up.fill", tint: DSColor.success)
                figure("\(model.summary.exerciseCount)", "summary.exercises", icon: "dumbbell.fill", tint: DSColor.accent)
            }
        }
    }

    private func figure(_ value: String, _ label: LocalizedStringKey, icon: String, tint: Color) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(spacing: Spacing.sm - 2) {
                    Image(systemName: icon).foregroundStyle(tint).accessibilityHidden(true)
                    Text(label).foregroundStyle(DSColor.textSecondary)
                }
                .font(DSFont.footnote.weight(.semibold))
                Text(verbatim: value).dsHero(size: 38).foregroundStyle(DSColor.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.5)
            }
        }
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
                        VStack(alignment: .leading, spacing: 0) {
                            Text(verbatim: row.exercise).font(DSFont.callout).foregroundStyle(DSColor.textPrimary)
                            Text(ActiveWorkoutView.recordName(row.kind))
                                .font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                        }
                        Spacer(minLength: Spacing.sm)
                        Text(verbatim: row.valueText).font(DSFont.numericMedium).foregroundStyle(DSColor.textPrimary)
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
                Text("summary.muscles.empty").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
            } else {
                Card {
                    MuscleMapView(intensities: model.muscleIntensities)
                        .frame(height: 260)
                        .frame(maxWidth: .infinity)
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
                        .font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                    Text("summary.comparison.sets \(signed(comparison.setDelta))")
                        .font(DSFont.caption).foregroundStyle(DSColor.textSecondary)
                } }
            } else {
                Text("summary.comparison.first").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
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
                            .font(.title2)
                            .foregroundStyle((model.rating ?? 0) >= value ? DSColor.accent : DSColor.textTertiary)
                            .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                    }
                    .accessibilityLabel("summary.feeling.value \(value)")
                    .accessibilityIdentifier("summary-feeling-\(value)")
                }
            }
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
                .padding(Spacing.md)
                .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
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
                    .font(DSFont.callout).redacted(reason: .placeholder)
            }
            .accessibilityIdentifier("summary-coach-loading")
        case .ready(let comment):
            Card {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Label("summary.coach.title", systemImage: "bubble.left.and.text.bubble.right")
                        .font(DSFont.overline).foregroundStyle(DSColor.textSecondary)
                    Text(verbatim: comment.text).font(DSFont.callout).foregroundStyle(DSColor.textPrimary)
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
