import DataKit
import DesignSystem
import SwiftUI

/// The daily target: a question or two, then the number, the dial that moves it, and where it comes from.
struct NutritionPlanView: View {
    let model: NutritionModel
    let onClose: () -> Void
    @State private var flow: NutritionPlanModel
    @State private var typing = false
    @State private var showsSources = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: NutritionModel, profile: NutritionProfile, onClose: @escaping () -> Void) {
        self.model = model
        self.onClose = onClose
        _flow = State(initialValue: NutritionPlanModel(profile: profile, record: model.record, userId: model.userId))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            page
                .id(flow.step)
                .transition(pageTransition)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if flow.step != .movement { footer }
        }
        .background { OnboardingBackdrop(picture: .rack, extraDim: flow.step == .plan ? 0.86 : 0.35) }
        .dsGlassSurfaces(false)
        .environment(\.colorScheme, .dark)
        .sheet(isPresented: $typing) {
            TypedTargetView(model: model, start: flow.plan.values, input: flow.input, beforeSaving: { await flow.keepWeight(on: model) }) { onClose() }
        }
        .sheet(isPresented: $showsSources) { NutritionSourcesSheet() }
        .screenIdentifier("nutrition-plan")
    }

    private var pageTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let edge: Edge = flow.isMovingForward ? .trailing : .leading
        return .asymmetric(insertion: .move(edge: edge).combined(with: .opacity), removal: .opacity)
    }

    private var header: some View {
        HStack {
            if flow.canGoBack {
                circle("chevron.left", "common.back", id: "plan-back") { withMotion(DSMotion.move) { flow.back() } }
            }
            Spacer()
            circle("xmark", "common.close", id: "plan-close", action: onClose)
        }
        .padding(.horizontal, Spacing.md).padding(.top, Spacing.sm)
    }

    private func circle(_ icon: String, _ label: LocalizedStringKey, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(DSFont.headline).foregroundStyle(.white)
                .frame(width: HitTarget.minimum, height: HitTarget.minimum)
                .background(.black.opacity(0.35), in: Circle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier(id)
    }

    @ViewBuilder private var page: some View {
        switch flow.step {
        case .weight:
            OnboardingPage(title: "nutrition.quiz.weight.title") {
                WeightRuler(
                    title: "nutrition.weight.field", tick: flow.scale.weightTick(kg: flow.weightKg), ticks: flow.scale.weightTicks,
                    scale: flow.scale, id: "plan-weight"
                ) { flow.setWeight(tick: $0) }
            }
        case .movement:
            OnboardingPage(title: "nutrition.plan.movement.title", subtitle: "nutrition.plan.movement.detail") {
                VStack(spacing: Spacing.sm) {
                    ForEach(ActivityLevel.asked, id: \.self) { level in
                        SelectableCard(
                            level.titleKey, subtitle: level.detailKey, systemImage: level.symbol, isSelected: flow.everyday == level
                        ) { answer(level) }
                        .accessibilityIdentifier("plan-movement-\(level.rawValue)")
                    }
                }
            }
        case .plan:
            ScrollView {
                PlanPage(flow: flow, onSources: { showsSources = true })
                    .padding(.horizontal, Spacing.lg).padding(.bottom, Spacing.lg)
                    .frame(maxWidth: 520).frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .fadesIntoFooter()
        }
    }

    private func answer(_ level: ActivityLevel) {
        flow.setEveryday(level)
        Task {
            // Long enough to see the answer taken.
            try? await Task.sleep(for: .milliseconds(220))
            guard flow.step == .movement else { return }
            withMotion(DSMotion.move) { flow.next() }
        }
    }

    private var footer: some View {
        VStack(spacing: Spacing.xs) {
            if flow.failed { Text("nutrition.save.failed").font(DSFont.footnote).foregroundStyle(DSColor.error) }
            if flow.step == .plan {
                PrimaryButton("nutrition.target.use", systemImage: "checkmark", isLoading: flow.isSaving) {
                    Task {
                        guard await flow.use(on: model) else { return Haptics.play(.error) }
                        Haptics.play(.success)
                        onClose()
                    }
                }
                .accessibilityIdentifier("plan-use")
                Button("nutrition.target.manual.title") { typing = true }
                    .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    .frame(minHeight: HitTarget.minimum)
                    .accessibilityIdentifier("plan-type")
            } else {
                PrimaryButton("common.next") { withMotion(DSMotion.move) { flow.next() } }
                    .accessibilityIdentifier("plan-next")
            }
        }
        .padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.sm)
        .frame(maxWidth: 520)
    }
}

/// A weight on the ruler with its number in large type.
struct WeightRuler: View {
    let title: LocalizedStringKey
    let tick: Int
    let ticks: ClosedRange<Int>
    let scale: BodyScale
    let id: String
    let set: (Int) -> Void
    @Environment(\.locale) private var locale

    private var value: String {
        WeightFormat.string(kilograms: scale.weightKg(tick), unit: scale.system == .metric ? .kilograms : .pounds, locale: locale)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(DSFont.headline).foregroundStyle(DSColor.textSecondary)
                Spacer(minLength: Spacing.sm)
                Text(verbatim: value).font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                    .contentTransition(.numericText(value: Double(tick)))
                    .dsAnimation(DSMotion.press, value: tick)
                    .accessibilityIdentifier("\(id)-value")
            }
            RulerDial(tick: Binding(get: { tick }, set: { set($0) }), in: ticks, majorEvery: scale.weightMajorEvery, value: value, label: scale.weightMark)
                .accessibilityLabel(title)
                .accessibilityIdentifier(id)
        }
    }
}

/// Start, today and goal on one line.
private struct WeightJourney: View {
    let flow: NutritionPlanModel
    let startKg: Double
    let share: Double
    @Environment(\.locale) private var locale

    private func text(_ kilograms: Double) -> String {
        WeightFormat.string(kilograms: kilograms, unit: flow.profile.weightUnit, locale: locale)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(DSColor.surfaceRaised)
                    Capsule().fill(DSColor.success).frame(width: max(8, proxy.size.width * share))
                }
                .dsAnimation(DSMotion.draw, value: share)
            }
            .frame(height: 8)
            AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                Text("nutrition.plan.journey.start \(text(startKg))")
                Spacer(minLength: Spacing.sm)
                Text("nutrition.plan.journey.now \(text(flow.weightKg))").foregroundStyle(DSColor.textPrimary)
            }
            .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("plan-journey")
    }
}

// MARK: - The number and everything that moves it

private struct PlanPage: View {
    let flow: NutritionPlanModel
    let onSources: () -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        let plan = flow.plan
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("nutrition.target.title").font(DSFont.headline).foregroundStyle(DSColor.textSecondary)
                    .accessibilityAddTraits(.isHeader)
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    Text(plan.values.calories, format: .number.locale(locale)).dsHero(.stage)
                        .contentTransition(.numericText(value: Double(plan.values.calories)))
                        .dsAnimation(DSMotion.move, value: plan.values.calories)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text("nutrition.unit.kcal").font(DSFont.title).foregroundStyle(DSColor.textSecondary)
                }
                .foregroundStyle(DSColor.textPrimary)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("plan-calories")
                MacroSplit(values: plan.values)
            }
            VStack(alignment: .leading, spacing: Spacing.sm) {
                PaceDial(stop: flow.stop, stops: flow.stops) { flow.setStop($0) }
                Text(verbatim: paceText(plan)).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                    .contentTransition(.opacity)
                    .accessibilityIdentifier("plan-pace-text")
                ForEach(notes(plan), id: \.self) { note in
                    Label(LocalizedStringKey(note), systemImage: "info.circle").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let ticks = flow.goalTicks {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    WeightRuler(
                        title: "nutrition.quiz.goalweight.label", tick: flow.goalTick, ticks: ticks, scale: flow.scale, id: "plan-goal"
                    ) { flow.setGoal(tick: $0) }
                        // Losing and gaining have rulers of their own.
                        .id(flow.wanted.direction)
                    if let journey = flow.journey { WeightJourney(flow: flow, startKg: journey.startKg, share: journey.share) }
                    if let weeks = flow.weeksToGoal {
                        Text("nutrition.plan.weeks \(weeks.lowerBound) \(weeks.upperBound)").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("plan-weeks")
                    }
                }
                .dsTransition(.opacity)
            }
            EnergyBreakdown(plan: plan, input: flow.input, onMovement: { flow.setEveryday($0) }, onForget: { flow.forgetLearned() })
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("nutrition.plan.disclaimer").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("nutrition.sources.link", action: onSources)
                    .font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.accent)
                    .frame(minHeight: HitTarget.minimum)
                    .accessibilityIdentifier("plan-sources")
            }
        }
        .dsAnimation(DSMotion.move, value: flow.wanted.direction)
    }

    private func paceText(_ plan: EnergyPlan) -> String {
        guard plan.direction != .maintain, abs(plan.weeklyChangeKg) >= 0.02 else {
            return LocalizedText.string("nutrition.plan.pace.keep", locale: locale)
        }
        let unit = flow.profile.weightUnit
        let number = unit.value(fromKilograms: abs(plan.weeklyChangeKg)).formatted(.number.precision(.fractionLength(0...2)).locale(locale))
        let key = plan.direction == .lose ? "nutrition.plan.pace.lose" : "nutrition.plan.pace.gain"
        return LocalizedText.string(key, locale: locale, "\(number) \(unit.symbol)")
    }

    private func notes(_ plan: EnergyPlan) -> [String] {
        var notes: [String] = []
        if flow.profile.isMinor {
            notes.append("nutrition.plan.guard.minor")
        } else if !EnergyPlanner.allowsLoss(flow.input) {
            notes.append("nutrition.plan.guard.underweight")
        }
        if plan.guards.contains(.goalReached) || (flow.hasReachedGoal && plan.direction == .maintain) { notes.append("nutrition.plan.guard.reached") }
        if plan.guards.contains(.floor) { notes.append("nutrition.plan.guard.floor") }
        if plan.guards.contains(.deficitLimited) { notes.append("nutrition.plan.guard.deficit") }
        return notes
    }
}

/// Lose … keep … gain, as stops the knob is pulled to.
struct PaceDial: View {
    let stop: Int
    let stops: ClosedRange<Int>
    let set: (Int) -> Void
    @Environment(\.locale) private var locale
    /// The finger, between the stops.
    @State private var pull: CGFloat?

    private let knob: CGFloat = 40

    var body: some View {
        VStack(spacing: Spacing.sm) {
            GeometryReader { proxy in
                let width = proxy.size.width - knob
                let step = width / CGFloat(max(stops.count - 1, 1))
                let zero = CGFloat(-stops.lowerBound) * step
                let x = pull ?? CGFloat(stop - stops.lowerBound) * step
                ZStack(alignment: .leading) {
                    Capsule().fill(DSColor.surfaceRaised).frame(height: 8).padding(.horizontal, knob / 2)
                    Capsule().fill(DSColor.accentFill).frame(width: abs(x - zero), height: 8).offset(x: min(x, zero) + knob / 2)
                    ForEach(stops, id: \.self) { mark in
                        let size: CGFloat = mark == 0 ? 12 : 6
                        Circle().fill(mark == 0 ? DSColor.textPrimary : DSColor.textTertiary).frame(width: size, height: size)
                            .position(x: CGFloat(mark - stops.lowerBound) * step + knob / 2, y: proxy.size.height / 2)
                    }
                    Circle().fill(.white).frame(width: knob, height: knob)
                        .overlay {
                            Image(systemName: symbol).font(DSFont.headline).foregroundStyle(DSColor.accentFill)
                                .contentTransition(.symbolEffect(.replace))
                        }
                        .shadow(color: DSColor.accentFill.opacity(0.7), radius: 12)
                        .offset(x: x)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { drag in
                            let at = min(max(drag.location.x - knob / 2, 0), width)
                            pull = at
                            choose(Int((at / step).rounded()) + stops.lowerBound)
                        }
                        .onEnded { _ in withMotion(DSMotion.state) { pull = nil } }
                )
            }
            .frame(height: HitTarget.button)
            HStack {
                if stops.lowerBound < 0 {
                    Text("nutrition.plan.dial.lose").frame(maxWidth: .infinity, alignment: .leading)
                    Text("nutrition.plan.dial.keep").frame(maxWidth: .infinity)
                } else {
                    Text("nutrition.plan.dial.keep").frame(maxWidth: .infinity, alignment: .leading)
                }
                Text("nutrition.plan.dial.gain").frame(maxWidth: .infinity, alignment: .trailing)
            }
            // The three words stand under the ends and the middle of the dial.
            .lineLimit(1).minimumScaleFactor(0.6)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .font(DSFont.footnote.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("nutrition.plan.dial.a11y"))
        .accessibilityValue(Text(verbatim: spoken))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: choose(stop + 1)
            case .decrement: choose(stop - 1)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("plan-dial")
    }

    private var symbol: String { stop < 0 ? "arrow.down" : stop > 0 ? "arrow.up" : "equal" }

    private var spoken: String {
        let plan = WeightPlan(stop: stop)
        let direction = switch plan.direction {
        case .lose: "nutrition.plan.dial.lose"
        case .maintain: "nutrition.plan.dial.keep"
        case .gain: "nutrition.plan.dial.gain"
        }
        let words = LocalizedText.string(direction, locale: locale)
        guard plan.direction != .maintain else { return words }
        return "\(words), \(LocalizedText.string("nutrition.quiz.pace.\(plan.pace.rawValue)", locale: locale))"
    }

    private func choose(_ new: Int) {
        let new = min(max(new, stops.lowerBound), stops.upperBound)
        guard new != stop else { return }
        Haptics.play(new == 0 ? .light : .selection)
        set(new)
    }
}

/// Protein, carbohydrates and fat: one bar cut into three, with the grams under it.
struct MacroSplit: View {
    let values: NutritionTargetValues
    @Environment(\.dynamicTypeSize) private var typeSize

    private var parts: [(title: LocalizedStringKey, grams: Int, kcal: Double, color: Color)] {
        [
            ("nutrition.macro.protein", values.proteinG, Double(values.proteinG * 4), DSColor.nutritionProtein),
            ("nutrition.macro.carbs", values.carbsG, Double(values.carbsG * 4), DSColor.nutritionCarbs),
            ("nutrition.macro.fat", values.fatG, Double(values.fatG * 9), DSColor.nutritionFat),
        ]
    }

    var body: some View {
        let total = max(parts.reduce(0) { $0 + $1.kcal }, 1)
        VStack(spacing: Spacing.sm) {
            GeometryReader { proxy in
                HStack(spacing: 3) {
                    ForEach(parts.indices, id: \.self) { index in
                        Capsule().fill(parts[index].color).frame(width: max((proxy.size.width - 6) * parts[index].kcal / total, 0))
                    }
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
            AdaptiveRow(spacing: Spacing.sm) {
                ForEach(parts.indices, id: \.self) { index in
                    figure {
                        Text(verbatim: "\(parts[index].grams) g").font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
                            .contentTransition(.numericText(value: Double(parts[index].grams)))
                        Text(parts[index].title).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .dsAnimation(DSMotion.move, value: values)
    }

    /// Grams over their name; in one line with it where the three stand under each other.
    private func figure(@ViewBuilder _ content: () -> some View) -> some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        return layout { content() }
    }
}

// MARK: - Where the number comes from

/// The parts of the day's energy as one bar; touching a part says what it is.
struct EnergyBreakdown: View {
    let plan: EnergyPlan
    let input: EnergyPlanner.Input
    /// Nil where the answer cannot be changed.
    var onMovement: ((ActivityLevel) -> Void)?
    /// Back to the plain formula.
    var onForget: (() -> Void)?
    @Environment(\.locale) private var locale
    @State private var open: Part?

    enum Part: String, CaseIterable, Identifiable {
        case resting, everyday, training, learned, goal
        var id: String { rawValue }

        var title: LocalizedStringKey {
            switch self {
            case .resting: "nutrition.plan.part.resting"
            case .everyday: "nutrition.plan.part.everyday"
            case .training: "nutrition.plan.part.training"
            case .learned: "nutrition.plan.part.learned"
            case .goal: "nutrition.plan.part.goal"
            }
        }

        var color: Color {
            switch self {
            case .resting: DSColor.accentFill
            case .everyday: DSColor.accent
            case .training: DSColor.success
            case .learned: DSColor.highlightFill
            case .goal: DSColor.textPrimary
            }
        }
    }

    private func amount(_ part: Part) -> Double {
        switch part {
        case .resting: plan.resting
        case .everyday: plan.everyday
        case .training: plan.training
        case .learned: plan.learned
        case .goal: plan.adjustment
        }
    }

    /// In the bar a correction downwards is taken off everyday life, so the parts still add up to the whole.
    private func barAmount(_ part: Part) -> Double { part == .everyday ? plan.everyday + min(plan.learned, 0) : amount(part) }

    private var parts: [Part] { Part.allCases.filter { ($0 != .goal && $0 != .learned) || abs(amount($0)) >= 5 } }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("nutrition.plan.why").font(DSFont.headline).foregroundStyle(DSColor.textPrimary).accessibilityAddTraits(.isHeader)
            bar
            VStack(spacing: 0) {
                ForEach(parts) { part in
                    row(part)
                    if part != parts.last { Divider().overlay(DSColor.separator) }
                }
            }
        }
        .padding(Spacing.md)
        .background(DSColor.surface.opacity(0.9), in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .dsAnimation(DSMotion.move, value: plan)
        .dsAnimation(DSMotion.move, value: open)
        .accessibilityIdentifier("plan-breakdown")
    }

    /// What a day uses; the share taken off is hatched out at the end, what is added stands beyond it.
    private var bar: some View {
        let total = max(plan.maintenance + max(plan.adjustment, 0), 1)
        return GeometryReader { proxy in
            ZStack(alignment: .leading) {
                HStack(spacing: 2) {
                    ForEach(parts.filter { barAmount($0) > 0 }) { part in
                        Rectangle().fill(part.color).opacity(open == nil || open == part ? 1 : 0.35)
                            .frame(width: max(proxy.size.width * barAmount(part) / total - 2, 0))
                            .onTapGesture { toggle(part) }
                    }
                }
                if plan.adjustment < 0 {
                    Rectangle().fill(DSColor.background.opacity(0.72))
                        .overlay(alignment: .leading) { Rectangle().fill(DSColor.textPrimary).frame(width: 3) }
                        .frame(width: proxy.size.width * -plan.adjustment / total)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
        }
        .frame(height: 28)
        .accessibilityHidden(true)
    }

    private func toggle(_ part: Part) {
        Haptics.play(.selection)
        open = open == part ? nil : part
    }

    private func row(_ part: Part) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Button { toggle(part) } label: {
                HStack(spacing: Spacing.sm) {
                    RoundedRectangle(cornerRadius: 3).fill(part.color).frame(width: 12, height: 12).accessibilityHidden(true)
                    AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                        Text(part.title).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary).multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: number(part)).font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary)
                            .contentTransition(.numericText(value: amount(part)))
                    }
                    Image(systemName: "chevron.down").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
                        .rotationEffect(.degrees(open == part ? 180 : 0)).accessibilityHidden(true)
                }
                .frame(minHeight: HitTarget.minimum)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("plan-part-\(part.rawValue)")
            if open == part {
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    explanation(part).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                    if part == .everyday, let onMovement { movement(onMovement) }
                    if part == .learned, let onForget {
                        Button("nutrition.plan.part.learned.forget") { onForget() }.font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.accent)
                            .frame(minHeight: HitTarget.minimum).accessibilityIdentifier("plan-forget-learned")
                    }
                }
                .padding(.bottom, Spacing.sm)
                .dsTransition(.opacity)
            }
        }
    }

    private func number(_ part: Part) -> String {
        let value = Int(amount(part).rounded())
        let text = abs(value).formatted(.number.locale(locale))
        return part == .resting ? text : "\(value < 0 ? "−" : "+")\(text)"
    }

    private func explanation(_ part: Part) -> Text {
        switch part {
        case .resting: return Text(input.ageYears <= 18 ? "nutrition.plan.part.resting.young" : "nutrition.plan.part.resting.detail")
        case .everyday: return Text("nutrition.plan.part.everyday.detail")
        case .training:
            let minutes = Int(input.training.minutesPerWeek.rounded())
            return input.training.isMeasured
                ? Text("nutrition.plan.part.training.measured \(minutes)") : Text("nutrition.plan.part.training.planned \(minutes)")
        case .learned: return Text("nutrition.plan.part.learned.detail")
        case .goal: return Text(plan.adjustment < 0 ? "nutrition.plan.part.goal.less" : "nutrition.plan.part.goal.more")
        }
    }

    private func movement(_ set: @escaping (ActivityLevel) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(ActivityLevel.asked, id: \.self) { level in
                Button {
                    Haptics.play(.selection)
                    set(level)
                } label: {
                    HStack {
                        Image(systemName: level.symbol).frame(width: 28).accessibilityHidden(true)
                        Text(level.titleKey)
                        Spacer()
                        if isChosen(level) { Image(systemName: "checkmark").accessibilityHidden(true) }
                    }
                    .font(DSFont.subheadline).foregroundStyle(isChosen(level) ? DSColor.accent : DSColor.textPrimary)
                    .frame(minHeight: HitTarget.minimum).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isChosen(level) ? .isSelected : [])
                .accessibilityIdentifier("plan-everyday-\(level.rawValue)")
            }
        }
    }

    private func isChosen(_ level: ActivityLevel) -> Bool { input.everyday == level || (level == .active && input.everyday == .veryActive) }
}

extension ActivityLevel {
    static let asked: [ActivityLevel] = [.sedentary, .light, .moderate, .active]

    var titleKey: LocalizedStringKey {
        switch self {
        case .sedentary: "nutrition.plan.movement.sedentary"
        case .light: "nutrition.plan.movement.light"
        case .moderate: "nutrition.plan.movement.moderate"
        case .active, .veryActive: "nutrition.plan.movement.active"
        }
    }

    var detailKey: LocalizedStringKey {
        switch self {
        case .sedentary: "nutrition.plan.movement.sedentary.detail"
        case .light: "nutrition.plan.movement.light.detail"
        case .moderate: "nutrition.plan.movement.moderate.detail"
        case .active, .veryActive: "nutrition.plan.movement.active.detail"
        }
    }

    var symbol: String {
        switch self {
        case .sedentary: "chair.fill"
        case .light: "figure.stand"
        case .moderate: "figure.walk"
        case .active, .veryActive: "hammer.fill"
        }
    }
}
