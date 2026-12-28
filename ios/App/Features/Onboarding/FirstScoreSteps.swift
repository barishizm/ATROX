import DataKit
import DesignSystem
import StrengthKit
import SwiftUI

// MARK: Best set

/// The first Strength Score, minutes after installing: one set the person remembers is turned on a ruler, and the
/// hundred people of their sex, age and weight light up while it turns. More lifts are welcome, none is required.
struct FirstSetStepView: View {
    @Bindable var model: OnboardingViewModel
    @Environment(\.locale) private var locale
    @State private var lift: BasicLift = .benchPress

    private var entry: LiftEntry { model.entry(for: lift) }
    private var scale: LiftScale { LiftScale(unit: model.weightUnit, isOneDumbbell: model.liftImplement == .dumbbell) }
    private var score: Double? { model.results.first { $0.lift == lift }?.score }
    /// The ruler rests here until it is touched; nothing counts before that.
    private var restingTick: Int {
        scale.tick(kilograms: OnboardingLifts.startingWeightKg(lift, implement: model.liftImplement, bodyweightKg: model.draft.weightKg))
    }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                ScrollView {
                    QuestionLayout(height: max(0, proxy.size.height - Spacing.sm - Spacing.lg), spacing: Spacing.md) {
                        VStack(alignment: .leading, spacing: Spacing.sm) {
                            Text("onboarding.lifts.title").dsHero(.title).foregroundStyle(DSColor.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityAddTraits(.isHeader)
                            Text("onboarding.lifts.subtitle").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                        }
                        .padding(.horizontal, Spacing.lg)
                        crowd.padding(.horizontal, Spacing.lg)
                    } answer: {
                        lifts
                        dial
                    }
                    .padding(.top, Spacing.sm)
                    .padding(.bottom, Spacing.lg)
                }
                .scrollBounceBehavior(.basedOnSize)
                .fadesIntoFooter()
            }
            footer
        }
    }

    private var crowd: some View {
        VStack(alignment: .leading, spacing: Spacing.sm + 4) {
            PopulationField(score: score)
            Group {
                if let score {
                    Text("onboarding.lifts.stronger \(PopulationField.passed(score))").foregroundStyle(DSColor.textPrimary)
                } else {
                    Text("onboarding.lifts.crowd").foregroundStyle(DSColor.textSecondary)
                }
            }
            .font(DSFont.headline)
            .contentTransition(.numericText(value: score ?? 0))
            .dsAnimation(DSMotion.state, value: score)
            .accessibilityIdentifier("onboarding-lifts-live")
        }
    }

    private var lifts: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.sm) {
                ForEach(OnboardingLifts.order, id: \.self) { item in chip(item) }
            }
            .dsGlassGroup()
            .padding(.horizontal, Spacing.lg)
        }
        .scrollIndicators(.hidden)
        // The shadows reach past the row.
        .scrollClipDisabled()
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    private func chip(_ item: BasicLift) -> some View {
        let isSelected = item == lift
        return Button {
            Haptics.play(.selection)
            withMotion(DSMotion.state) { lift = item }
        } label: {
            HStack(spacing: Spacing.xs) {
                if model.entry(for: item).isComplete {
                    Image(systemName: "checkmark").font(DSFont.footnote.weight(.bold)).accessibilityHidden(true)
                }
                Text(LiftNames.short(item)).font(DSFont.subheadline.weight(.semibold))
            }
            .padding(.horizontal, Spacing.md)
            .frame(minHeight: HitTarget.minimum)
            .dsGlassChip(isOn: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(LiftNames.title(item, implement: model.liftImplement)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("onboarding-lift-\(item.rawValue)")
    }

    private var dial: some View {
        let tick = entry.weightKg.map(scale.tick(kilograms:)) ?? restingTick
        let weight = scale.value(tick)
        let reps = entry.reps ?? OnboardingLifts.defaultReps
        return VStack(spacing: Spacing.md) {
            // Side by side where it fits; larger text puts the repetitions below the weight.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                    weightLabel(weight, tick: tick)
                    Spacer(minLength: Spacing.sm)
                    repsControl(reps, tick: tick)
                }
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    weightLabel(weight, tick: tick)
                    repsControl(reps, tick: tick)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Spacing.lg)
            // Keeps its place when it goes: the ruler must not move away under the finger.
            Text("onboarding.lifts.hint").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Spacing.lg)
                .opacity(entry.isComplete ? 0 : 1)
                .accessibilityHidden(entry.isComplete)
            RulerDial(
                tick: Binding(get: { tick }, set: { model.setLiftWeight(lift, value: scale.value($0)) }),
                in: scale.ticks, majorEvery: scale.majorEvery,
                value: "\(weight.formatted(.number.locale(locale))) \(model.weightUnit.symbol)"
            ) { Int(scale.value($0)).formatted(.number.grouping(.never)) }
            // A new ruler for every lift: one still running from the last lift must not write into this one.
            .id(lift)
            .accessibilityLabel(Text("onboarding.lifts.weight"))
            .accessibilityIdentifier("onboarding-lift-weight")
        }
    }

    /// Touching the number takes it as it stands: the suggested weight may already be right.
    private func weightLabel(_ weight: Double, tick: Int) -> some View {
        Button {
            Haptics.play(.selection)
            commit(tick)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                Text(verbatim: weight.formatted(.number.precision(.fractionLength(0...1)).locale(locale)))
                    .dsHero(.stage)
                    .contentTransition(.numericText(value: weight))
                    .dsAnimation(DSMotion.press, value: weight)
                Text(verbatim: model.weightUnit.symbol).font(DSFont.title).foregroundStyle(DSColor.textSecondary)
                if model.liftImplement == .dumbbell {
                    Text("onboarding.lifts.each").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                }
            }
            .lineLimit(1)
            .foregroundStyle(entry.isComplete ? DSColor.textPrimary : DSColor.textTertiary)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityIdentifier("onboarding-lift-accept")
    }

    private func commit(_ tick: Int) {
        guard entry.weightKg == nil else { return }
        model.setLiftWeight(lift, value: scale.value(tick))
    }

    private func repsControl(_ reps: Int, tick: Int) -> some View {
        HStack(spacing: 0) {
            step("minus", "onboarding.lifts.reps.less", enabled: reps > OnboardingLifts.repsRange.lowerBound, tick) { reps - 1 }
            VStack(spacing: 0) {
                Text(verbatim: "\(reps)").font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                    .contentTransition(.numericText(value: Double(reps)))
                    .dsAnimation(DSMotion.state, value: reps)
                Text("onboarding.lifts.reps").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).lineLimit(1).minimumScaleFactor(0.5)
            }
            .frame(minWidth: 52)
            .accessibilityElement(children: .combine)
            step("plus", "onboarding.lifts.reps.more", enabled: reps < OnboardingLifts.repsRange.upperBound, tick) { reps + 1 }
        }
        .background(DSColor.surfaceRaised, in: DSButtonShape())
    }

    private func step(_ icon: String, _ label: LocalizedStringKey, enabled: Bool, _ tick: Int, _ value: @escaping () -> Int) -> some View {
        Button {
            Haptics.play(.selection)
            commit(tick)
            model.setLiftReps(lift, reps: value())
        } label: {
            Image(systemName: icon).font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                .frame(width: HitTarget.minimum, height: HitTarget.button).contentShape(Rectangle())
        }
        .buttonRepeatBehavior(.enabled)
        .buttonStyle(PressScaleStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(label)
        .accessibilityIdentifier("onboarding-lift-reps-\(icon)")
    }

    private var footer: some View {
        VStack(spacing: Spacing.xs) {
            if model.saveFailed {
                Text("onboarding.saveError").font(DSFont.footnote).foregroundStyle(DSColor.error)
            }
            PrimaryButton("onboarding.lifts.seeScore", isLoading: model.isSaving) { Task { await model.advance() } }
                .disabled(model.reportedSets.isEmpty)
                .accessibilityIdentifier("onboarding-lifts-continue")
            Button {
                Task { await model.skipLifts() }
            } label: {
                Text("onboarding.lifts.skipAll").font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
            }
            .disabled(model.isSaving)
            .accessibilityIdentifier("onboarding-lifts-skip")
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.bottom, Spacing.sm)
        .frame(maxWidth: 520)
    }
}

/// Ticks of the weight ruler in the person's unit: 2.5 kg or 5 lb apart.
struct LiftScale: Equatable {
    let unit: WeightUnit
    /// The heaviest lift the ruler has to hold; a leg press goes further than the four lifts asked at the start.
    var heaviestKg = 0.0
    /// The weight in one hand: no gym has a dumbbell beyond 100 kg.
    var isOneDumbbell = false

    var step: Double { unit == .kilograms ? 2.5 : 5 }
    var ticks: ClosedRange<Int> {
        guard !isOneDumbbell else { return 1...(unit == .kilograms ? 40 : 44) }
        return 1...max(unit == .kilograms ? 140 : 154, Int(unit.value(fromKilograms: heaviestKg) / step) + 60)
    }
    /// A number every 10 kg or 20 lb.
    var majorEvery: Int { 4 }

    func value(_ tick: Int) -> Double { Double(tick) * step }

    func tick(kilograms: Double) -> Int {
        let tick = Int((unit.value(fromKilograms: kilograms) / step).rounded())
        return min(max(tick, ticks.lowerBound), ticks.upperBound)
    }
}

enum LiftNames {
    static func title(_ lift: BasicLift, implement: LiftImplement) -> LocalizedStringKey {
        // Built from a plain String: an interpolated literal would look up "%@" placeholders and show the raw key.
        let key = "onboarding.lift." + lift.rawValue + "." + implement.rawValue
        return LocalizedStringKey(key)
    }

    static func short(_ lift: BasicLift) -> LocalizedStringKey {
        let key = "onboarding.lift." + lift.rawValue + ".short"
        return LocalizedStringKey(key)
    }
}

// MARK: Reveal

/// The score is told in the order it is understood: the crowd fills, the number arrives with it, then the level gets
/// its name. Touching the page jumps to the end.
struct FirstScoreRevealView: View {
    @Bindable var model: OnboardingViewModel
    let proceed: () -> Void
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage = Stage.waiting

    private enum Stage: Int { case waiting, counting, named }

    private var results: [LiftResult] { model.results.sorted { $0.score > $1.score } }

    var body: some View {
        VStack(spacing: 0) {
            if let score = model.overallScore {
                GeometryReader { proxy in
                    ScrollView {
                        reveal(score)
                            .padding(Spacing.lg)
                            .frame(maxWidth: 520)
                            .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .bottom)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.hidden)
                    .fadesIntoFooter()
                }
                .contentShape(Rectangle())
                .onTapGesture { show(.named) }
                .task { await play() }
                PrimaryButton("onboarding.result.continue") { proceed() }
                    .accessibilityIdentifier("onboarding-result-continue")
                    .padding(.horizontal, Spacing.lg)
                    .padding(.bottom, Spacing.md)
                    .frame(maxWidth: 520)
                    .opacity(stage == .named ? 1 : 0)
                    .disabled(stage != .named)
            }
        }
        .overlay {
            if stage == .named { ConfettiBurst(trigger: 1, origin: UnitPoint(x: 0.5, y: 0.3)).ignoresSafeArea() }
        }
    }

    private func reveal(_ score: Double) -> some View {
        let level = ScoreLevel(score: score)
        return VStack(alignment: .leading, spacing: Spacing.lg) {
            MascotView(pose: .flex, size: 88, popsIn: true)
                .opacity(stage == .named ? 1 : 0)
                .scaleEffect(stage == .named ? 1 : 0.6, anchor: .bottomLeading)
            VStack(alignment: .leading, spacing: 0) {
                Text("onboarding.result.title").font(DSFont.headline).foregroundStyle(DSColor.textSecondary)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.md) { figures(score, level: level) }
                    VStack(alignment: .leading, spacing: 0) { figures(score, level: level) }
                }
                .accessibilityElement(children: .combine)
            }
            PopulationField(score: stage == .waiting ? nil : score)
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("onboarding.lifts.stronger \(PopulationField.passed(score))").font(DSFont.headline)
                    .foregroundStyle(DSColor.textPrimary).fixedSize(horizontal: false, vertical: true)
                ForEach(results) { result in row(result) }
                Text("onboarding.result.note").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Spacing.xs)
            }
            .opacity(stage == .named ? 1 : 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func figures(_ score: Double, level: ScoreLevel) -> some View {
        Group {
            if stage == .waiting {
                Text(verbatim: "0")
            } else {
                CountUpText(to: Int(score.rounded()), duration: 1.1)
            }
        }
        .dsHero(.clock)
        .foregroundStyle(DSColor.textPrimary)
        .lineLimit(1)
        .accessibilityIdentifier("onboarding-result-score")
        Text(verbatim: level.localizedName(locale: locale))
            .font(DSFont.numericLarge).foregroundStyle(DSColor.level(level))
            .lineLimit(1).minimumScaleFactor(0.5)
            .opacity(stage == .named ? 1 : 0)
            .scaleEffect(stage == .named ? 1 : 1.5, anchor: .leading)
    }

    private func row(_ result: LiftResult) -> some View {
        HStack(spacing: Spacing.sm) {
            AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
                Text(LiftNames.title(result.lift, implement: model.liftImplement)).font(DSFont.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let kg = model.entry(for: result.lift).weightKg, let reps = model.entry(for: result.lift).reps {
                    Text(verbatim: "\(WeightFormat.string(kilograms: kg, unit: model.weightUnit, locale: locale)) × \(reps)")
                        .font(DSFont.numericSmall).foregroundStyle(DSColor.textSecondary)
                }
            }
            Text(verbatim: "\(Int(result.score.rounded()))").font(DSFont.numericMedium)
                .foregroundStyle(DSColor.level(ScoreLevel(score: result.score)))
                .frame(minWidth: 32, alignment: .trailing)
        }
        .foregroundStyle(DSColor.textPrimary)
        .accessibilityElement(children: .combine)
    }

    private func play() async {
        guard !reduceMotion else { return show(.named) }
        try? await Task.sleep(for: .milliseconds(450))
        guard !Task.isCancelled else { return }
        show(.counting)
        try? await Task.sleep(for: .milliseconds(1350))
        guard !Task.isCancelled else { return }
        show(.named)
    }

    private func show(_ next: Stage) {
        guard next.rawValue > stage.rawValue else { return }
        withMotion(next == .named ? DSMotion.celebrate : DSMotion.state) { stage = next }
        if next == .counting { Haptics.play(HapticMoment.countUp) } else if next == .named { Haptics.play(HapticMoment.reveal) }
    }
}
