import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

/// The goals on the Today page: a card for each, or one line that invites to set the first.
struct GoalsSection: View {
    private struct Edited: Identifiable {
        /// nil: a new goal, the lift is chosen in the sheet.
        let exerciseId: String?
        var id: String { exerciseId ?? "new" }
    }

    @Environment(AppContainer.self) private var container
    @State private var model: GoalsModel?
    @State private var edited: Edited?

    var body: some View {
        // A stack, not a group: an empty group would never run the task that fills it.
        VStack(spacing: 0) {
            if let model, isShown {
                VStack(alignment: .leading, spacing: Spacing.sm + 4) {
                    if model.rows.isEmpty {
                        GoalInvite { edited = Edited(exerciseId: nil) }
                    } else {
                        header(model)
                        ForEach(model.rows) { row in
                            GoalCard(row: row, model: model) { edited = Edited(exerciseId: row.id) }
                        }
                    }
                }
                .dsAnimation(DSMotion.move, value: model.rows)
                .sheet(item: $edited) { item in LiftGoalSheet(model: model, exerciseId: item.exerciseId) }
            }
        }
        .padding(.bottom, isShown ? 0 : -Spacing.lg)  // takes back the page's spacing while empty
        // Even while there is nothing to show: the first score brings the invitation.
        .onChange(of: model?.overview) { Task { await model?.load() } }
        // Set on an exercise's page or reached in a workout.
        .onChange(of: model?.store.goals) { Task { await model?.load() } }
        .task(id: container.unitRevision) { model = await container.makeGoalsModel() }
    }

    private var isShown: Bool { model.map { !$0.lifts.isEmpty || !$0.rows.isEmpty } ?? false }

    private func header(_ model: GoalsModel) -> some View {
        HStack {
            Text("goal.section").font(DSFont.title).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
            Spacer(minLength: Spacing.sm)
            if model.store.open.count < LiftGoalStore.limit, model.lifts.contains(where: { model.store.goal(for: $0.id) == nil }) {
                Button { edited = Edited(exerciseId: nil) } label: {
                    Image(systemName: "plus").font(.title3.weight(.semibold)).foregroundStyle(DSColor.accent)
                        .frame(minWidth: HitTarget.minimum, minHeight: HitTarget.minimum, alignment: .trailing).contentShape(Rectangle())
                }
                .accessibilityLabel(Text("goal.set"))
                .accessibilityIdentifier("goal-add")
            }
        }
    }
}

private struct GoalInvite: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.md) {
                Image(systemName: "flag.checkered").font(.title2.weight(.semibold)).foregroundStyle(DSColor.accent).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    Text("goal.invite.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    Text("goal.invite.message").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: Spacing.sm)
                Image(systemName: "chevron.right").font(DSFont.callout.weight(.semibold)).foregroundStyle(DSColor.textTertiary)
                    .accessibilityHidden(true)
            }
            .padding(Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityIdentifier("goal-invite")
    }
}

/// One goal: where the lift stands, a ruler that is lit up to there, and when the flag comes within reach.
struct GoalCard: View {
    let row: GoalsModel.Row
    let model: GoalsModel
    let onEdit: () -> Void
    @Environment(AppContainer.self) private var container
    @State private var showsPaywall = false

    private var isReached: Bool { row.goal.reachedAt != nil }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Button(action: onEdit) {
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        Text(verbatim: row.name).font(DSFont.headline).foregroundStyle(DSColor.textPrimary).lineLimit(1)
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .lastTextBaseline) { figures }
                            VStack(alignment: .leading) { figures }
                        }
                        GoalRuler(fraction: row.fraction, isReached: isReached).frame(height: 34)
                        if let reached = row.goal.reachedAt {
                            Text("goal.reached.on \(reached.formatted(.dateTime.day().month(.wide).locale(model.locale)))")
                                .font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityElement(children: .combine)
                .accessibilityHint(Text("goal.change"))
                .accessibilityIdentifier("goal-\(row.id)")
                if !isReached { outlook }
            }
        }
        .sheet(isPresented: $showsPaywall) { PaywallSheet(feature: .forecast) }
    }

    @ViewBuilder private var figures: some View {
        Text(verbatim: model.weightText(isReached ? row.goal.targetKg : row.currentKg, isAdded: row.isAdded)).dsHero(size: 44, weight: .black)
            .foregroundStyle(isReached ? DSColor.highlight : DSColor.textPrimary).lineLimit(1).minimumScaleFactor(0.6)
        Spacer(minLength: Spacing.sm)
        if !isReached {
            Label { Text(verbatim: model.weightText(row.goal.targetKg, isAdded: row.isAdded)) } icon: { Image(systemName: "flag.checkered") }
                .font(DSFont.numericMedium).foregroundStyle(DSColor.textSecondary)
                .accessibilityLabel(Text("goal.target.a11y \(model.weightText(row.goal.targetKg, isAdded: row.isAdded))"))
        }
    }

    @ViewBuilder private var outlook: some View {
        if case .around(let date) = row.outlook, FeatureGate.isLocked(.forecast, isPro: container.purchases.isPro) {
            // Shown only when there is a date behind the lock.
            Button { showsPaywall = true } label: {
                Label("goal.outlook.locked", systemImage: "lock.fill").font(DSFont.callout.weight(.semibold)).foregroundStyle(DSColor.accent)
                    .frame(minHeight: HitTarget.minimum).contentShape(Rectangle())
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityValue(Text(verbatim: ""))
            .accessibilityIdentifier("goal-outlook-locked")
            .id(date)
        } else {
            Text(outlookText).font(DSFont.callout).foregroundStyle(DSColor.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var outlookText: LocalizedStringKey {
        switch row.outlook {
        case .around(let date): "goal.outlook.date \(date.formatted(.dateTime.day().month(.wide).locale(model.locale)))"
        case .beyondForecast: "goal.outlook.beyond"
        case .reached, .unknown: "goal.outlook.unknown \(model.weightText(max(row.goal.targetKg - row.currentKg, 0)))"
        }
    }
}

/// The weight ruler of the app as a way to go: ticks lit up to today's strength, the last one is the goal.
struct GoalRuler: View {
    var fraction: Double
    var isReached = false
    @State private var shown = 0.0

    var body: some View {
        GoalTicks(shown: shown, isReached: isReached)
            .onAppear { move() }
            .onChange(of: fraction) { move() }
            .accessibilityHidden(true)
    }

    private func move() { withMotion(DSMotion.draw) { shown = fraction } }
}

@Animatable
private struct GoalTicks: View {
    var shown: Double
    @AnimatableIgnored let isReached: Bool
    private static let count = 41

    var body: some View {
        Canvas { context, size in
            let gap = (size.width - 3) / Double(Self.count - 1)
            let here = Int((shown * Double(Self.count - 1)).rounded())
            for index in 0..<Self.count {
                let isMajor = index.isMultiple(of: 10)
                let isHere = index == here
                let height = isHere ? size.height : size.height * (isMajor ? 0.62 : 0.38)
                let width: CGFloat = isHere ? 4 : 2
                let rect = CGRect(x: 1.5 + Double(index) * gap - width / 2, y: size.height - height, width: width, height: height)
                context.fill(Path(roundedRect: rect, cornerRadius: width / 2), with: .color(colour(index, here: here)))
            }
        }
    }

    private func colour(_ index: Int, here: Int) -> Color {
        if isReached { return DSColor.highlight }
        if index == here { return DSColor.textPrimary }
        return index < here ? DSColor.accent : DSColor.textTertiary.opacity(0.6)
    }
}

/// Paper falls on the page; this says what for.
struct GoalReachedCard: View {
    let name: String
    let target: String

    var body: some View {
        HStack(spacing: Spacing.md) {
            MascotView(pose: .trophy, size: 104, popsIn: true)
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("goal.reached").font(DSFont.headline).foregroundStyle(DSColor.highlight)
                Text(verbatim: target).dsHero(size: 48, weight: .black).foregroundStyle(DSColor.textPrimary).lineLimit(1).minimumScaleFactor(0.5)
                Text(verbatim: name).font(DSFont.callout).foregroundStyle(DSColor.textSecondary).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.md)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("goal-reached")
    }
}

// MARK: - Setting one

/// Choose a lift, turn the ruler to the weight. The number says at once how far it is and which level it means.
struct LiftGoalSheet: View {
    let model: GoalsModel
    /// Fixed when an existing goal or one exercise's page opened the sheet.
    let exerciseId: String?
    @Environment(\.dismiss) private var dismiss
    @State private var picked: String?
    @State private var tick = 1
    @State private var levels: [(level: ScoreLevel, kg: Double)] = []
    @State private var isSaving = false

    private var scale: LiftScale { LiftScale(unit: model.unit, heaviestKg: lift?.currentKg ?? 0) }
    /// Three open goals are the limit; the reached one that opened this sheet is no longer one of them.
    private var isFull: Bool { picked.map { !model.store.canAdd($0) } ?? false }
    private var lift: GoalsModel.Lift? { model.lifts.first { $0.id == picked } }
    private var existing: LiftGoal? { picked.flatMap { model.store.goal(for: $0) } }
    private var targetKg: Double { model.unit.kilograms(from: scale.value(tick)) }
    /// New goals go to lifts that have none.
    private var choices: [GoalsModel.Lift] { model.lifts.filter { model.store.goal(for: $0.id) == nil } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.lg) {
                    if exerciseId == nil { chips } else if let lift {
                        Text(verbatim: lift.name).font(DSFont.title).foregroundStyle(DSColor.textPrimary).padding(.horizontal, Spacing.md)
                    }
                    if let lift { dial(lift) } else if exerciseId != nil {
                        Text("goal.noEstimate").font(DSFont.callout).foregroundStyle(DSColor.textSecondary).padding(.horizontal, Spacing.md)
                    }
                }
                .padding(.vertical, Spacing.md)
            }
            .scrollBounceBehavior(.basedOnSize)
            .workoutScreen()
            .safeAreaInset(edge: .bottom) { actions }
            .navigationTitle(existing == nil ? "goal.set" : "goal.change")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
                    .sharedBackgroundVisibility(.hidden)
            }
        }
        .presentationDetents([.fraction(0.68), .large])
        .presentationBackground(DSColor.background)
        .onAppear { pick(exerciseId ?? choices.first?.id) }
        .task(id: picked) { if let picked { levels = await model.levels(picked) } }
        .accessibilityIdentifier("goal-sheet")
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.sm) {
                ForEach(choices) { item in
                    let isOn = item.id == picked
                    Button {
                        Haptics.play(.selection)
                        withMotion(DSMotion.state) { pick(item.id) }
                    } label: {
                        Text(verbatim: item.name).font(DSFont.callout.weight(.semibold))
                            .foregroundStyle(isOn ? DSColor.background : DSColor.textPrimary)
                            .padding(.horizontal, Spacing.md).frame(minHeight: HitTarget.minimum)
                            .background(isOn ? DSColor.textPrimary : DSColor.surfaceRaised, in: DSButtonShape())
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(.horizontal, Spacing.md)
        }
        .scrollIndicators(.hidden)
    }

    private func dial(_ lift: GoalsModel.Lift) -> some View {
        let first = scale.tick(kilograms: lift.currentKg) + 1
        return VStack(alignment: .leading, spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: model.weightText(targetKg, isAdded: lift.isAdded)).dsHero(size: 84, weight: .black).foregroundStyle(DSColor.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: Double(tick)))
                    .dsAnimation(DSMotion.press, value: tick)
                    .padding(.bottom, Spacing.sm)  // the g of "kg" hangs into the next line
                Text("goal.gap \(model.weightText(targetKg - lift.currentKg)) \(model.weightText(lift.currentKg, isAdded: lift.isAdded))")
                    .font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                if let level = levels.last(where: { $0.kg <= targetKg })?.level {
                    Text("goal.level \(level.localizedName(locale: model.locale))").font(DSFont.headline).foregroundStyle(DSColor.level(level))
                        .padding(.top, Spacing.xs)
                }
            }
            .padding(.horizontal, Spacing.md)
            RulerDial(
                tick: $tick, in: min(first, scale.ticks.upperBound - 1)...min(first + 60, scale.ticks.upperBound), majorEvery: scale.majorEvery,
                value: model.weightText(targetKg, isAdded: lift.isAdded)
            ) { Int(scale.value($0)).formatted(.number.grouping(.never)) }
            .id(lift.id)
            .accessibilityLabel(Text("goal.target"))
            .accessibilityIdentifier("goal-weight")
            Text(lift.isAdded ? "goal.note.added" : "goal.note").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Spacing.md)
        }
    }

    private var actions: some View {
        VStack(spacing: Spacing.xs) {
            if isFull {
                Text("goal.full").font(DSFont.callout).foregroundStyle(DSColor.textSecondary).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            PrimaryButton(existing == nil ? "goal.save" : "common.save", isLoading: isSaving) {
                guard let picked else { return }
                isSaving = true
                Task {
                    await model.set(picked, targetKg: targetKg)
                    dismiss()
                }
            }
            .disabled(lift == nil || isFull)
            .accessibilityIdentifier("goal-save")
            if let id = exerciseId, model.store.goals.contains(where: { $0.exerciseId == id }) {
                Button("goal.remove", role: .destructive) {
                    Task {
                        await model.remove(id)
                        dismiss()
                    }
                }
                .font(DSFont.callout.weight(.semibold)).foregroundStyle(DSColor.error).frame(minHeight: HitTarget.minimum)
                .accessibilityIdentifier("goal-remove")
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
        .dockGround(DSColor.background)
    }

    private func pick(_ id: String?) {
        picked = id
        guard let id, let lift = model.lifts.first(where: { $0.id == id }) else { return }
        let scale = LiftScale(unit: model.unit, heaviestKg: lift.currentKg)
        let target = model.store.goal(for: id)?.targetKg ?? GoalsModel.suggestion(currentKg: lift.currentKg, unit: model.unit)
        tick = max(scale.tick(kilograms: target), scale.tick(kilograms: lift.currentKg) + 1)
    }
}
