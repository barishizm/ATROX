import DataKit
import DesignSystem
import SwiftUI

/// One selectable answer: the stored value plus its card texts.
private struct Option<Value: Hashable>: Identifiable {
    let value: Value
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    var picture = ""
    var id: Value { value }

    /// `key` is the title's string key; the description lives under `<key>.detail`.
    init(_ value: Value, _ key: String, picture: String = "") {
        self.value = value
        title = LocalizedStringKey(key)
        detail = LocalizedStringKey(key + ".detail")
        self.picture = picture
    }
}

// MARK: Picture tiles

/// Four answers as photographs, two by two; one below the other in the accessibility text sizes.
private struct PictureChoice<Value: Hashable & RawRepresentable>: View where Value.RawValue == String {
    let options: [Option<Value>]
    let selection: Value?
    let idPrefix: String
    let onSelect: (Value) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.sm + 4), count: typeSize.isAccessibilitySize ? 1 : 2)
        LazyVGrid(columns: columns, spacing: Spacing.sm + 4) {
            ForEach(options) { option in
                Button {
                    Haptics.play(.selection)
                    withMotion(DSMotion.state) { onSelect(option.value) }
                } label: {
                    PictureTile(
                        picture: option.picture, title: option.title, detail: option.detail, isSelected: selection == option.value,
                        stepsBack: selection != nil && selection != option.value
                    )
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityAddTraits(selection == option.value ? .isSelected : [])
                .accessibilityIdentifier("\(idPrefix)-\(option.value.rawValue)")
            }
        }
    }
}

private struct PictureTile: View {
    let picture: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let isSelected: Bool
    let stepsBack: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Spacer(minLength: 72)
            Text(title).font(DSFont.headline).foregroundStyle(.white)
            Text(detail).font(DSFont.footnote).foregroundStyle(.white.opacity(0.8)).lineLimit(3)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(Spacing.sm + 4)
        .frame(maxWidth: .infinity, minHeight: 184, maxHeight: .infinity, alignment: .bottomLeading)
        .background {
            Color.black
                .overlay(alignment: .top) { Image(picture).resizable().scaledToFill().scaleEffect(isSelected ? 1.06 : 1, anchor: .top) }
                .overlay {
                    LinearGradient(
                        colors: [.black.opacity(0), .black.opacity(0.9)],
                        startPoint: UnitPoint(x: 0.5, y: 0.3), endPoint: UnitPoint(x: 0.5, y: 0.85)
                    )
                }
                .accessibilityHidden(true)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(isSelected ? DSColor.accent : .white.opacity(0.14), lineWidth: isSelected ? 3 : 1))
        .opacity(stepsBack ? 0.55 : 1)
        .contentShape(shape)
    }
}

// MARK: Goal

struct GoalStepView: View {
    @Bindable var model: OnboardingViewModel
    let answered: () -> Void

    private static let options: [Option<Goal>] = [
        Option(.strength, "onboarding.goal.strength", picture: "SetupGoalStrength"),
        Option(.muscleGain, "onboarding.goal.muscle", picture: "SetupGoalMuscle"),
        Option(.fatLoss, "onboarding.goal.fat", picture: "SetupGoalFat"),
        Option(.generalHealth, "onboarding.goal.health", picture: "SetupGoalHealth"),
    ]

    var body: some View {
        OnboardingPage(title: "onboarding.goal.title", subtitle: "onboarding.goal.subtitle") {
            PictureChoice(options: Self.options, selection: model.draft.goal, idPrefix: "onboarding-goal") {
                model.setGoal($0)
                answered()
            }
        }
    }
}

// MARK: Equipment

struct EquipmentStepView: View {
    @Bindable var model: OnboardingViewModel
    let answered: () -> Void

    private static let options: [Option<EquipmentAccess>] = [
        Option(.fullGym, "onboarding.equipment.gym", picture: "SetupEquipmentGym"),
        Option(.homeBarbell, "onboarding.equipment.homeBarbell", picture: "SetupEquipmentBarbell"),
        Option(.homeDumbbell, "onboarding.equipment.homeDumbbell", picture: "SetupEquipmentDumbbell"),
        Option(.bodyweightOnly, "onboarding.equipment.bodyweight", picture: "SetupEquipmentBodyweight"),
    ]

    var body: some View {
        OnboardingPage(title: "onboarding.equipment.title", subtitle: "onboarding.equipment.subtitle") {
            PictureChoice(options: Self.options, selection: model.draft.equipment, idPrefix: "onboarding-equipment") {
                model.setEquipment($0)
                answered()
            }
        }
    }
}

// MARK: Experience

/// The longer someone has trained, the more plates go on the bar.
struct ExperienceStepView: View {
    @Bindable var model: OnboardingViewModel
    let answered: () -> Void

    private static let options: [Option<Experience>] = [
        Option(.noExperience, "onboarding.experience.none"),
        Option(.under6Months, "onboarding.experience.under6"),
        Option(.sixMonthsToTwoYears, "onboarding.experience.6to24"),
        Option(.twoToFiveYears, "onboarding.experience.2to5"),
        Option(.over5Years, "onboarding.experience.over5"),
    ]

    private var plates: Int { Self.options.firstIndex { $0.value == model.draft.experience } ?? 0 }

    var body: some View {
        OnboardingPage(title: "onboarding.experience.title") {
            ExperienceBar(plates: plates).frame(height: 84).padding(.horizontal, -Spacing.lg)
            VStack(spacing: Spacing.sm) {
                ForEach(Self.options) { option in
                    SelectableCard(option.title, subtitle: option.detail, isSelected: model.draft.experience == option.value) {
                        withMotion(DSMotion.celebrate) { model.setExperience(option.value) }
                        answered()
                    }
                    .accessibilityIdentifier("onboarding-experience-\(option.value.rawValue)")
                }
            }
        }
    }
}

/// A barbell seen from the front with up to four plates a side; new plates slide on from outside. Empty it still reads as
/// a bar: a thin shaft between two collars, with thick sleeves to load.
private struct ExperienceBar: View {
    let plates: Int

    private static let heights: [CGFloat] = [1, 0.84, 0.66, 0.46]
    private static let steel = LinearGradient(
        colors: [Color(white: 0.92), Color(white: 0.62), Color(white: 0.34)], startPoint: .top, endPoint: .bottom
    )

    var body: some View {
        GeometryReader { proxy in
            let shaft = proxy.size.width * 0.42
            ZStack {
                Rectangle().fill(Self.steel).frame(width: shaft, height: 6)
                HStack(spacing: shaft) {
                    side(height: proxy.size.height, isLeading: true)
                    side(height: proxy.size.height, isLeading: false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }

    private func side(height: CGFloat, isLeading: Bool) -> some View {
        HStack(spacing: 3) {
            ForEach(isLeading ? [3, 2, 1, 0] : [0, 1, 2, 3], id: \.self) { index in
                let isOn = index < plates
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(index == 0 ? AnyShapeStyle(DSColor.accentFill) : AnyShapeStyle(DSColor.surfaceOverlay))
                    .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.white.opacity(0.25), lineWidth: 1))
                    .frame(width: 15, height: height * Self.heights[index])
                    .offset(x: isOn ? 0 : (isLeading ? -90 : 90))
                    .opacity(isOn ? 1 : 0)
            }
        }
        .padding(isLeading ? .trailing : .leading, 3)
        .padding(isLeading ? .leading : .trailing, 14)
        .background { RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Self.steel).frame(height: 13) }
        .overlay(alignment: isLeading ? .trailing : .leading) {
            RoundedRectangle(cornerRadius: 2, style: .continuous).fill(Self.steel).frame(width: 7, height: 26).offset(x: isLeading ? 7 : -7)
        }
    }
}

// MARK: Training days

/// The days themselves instead of a number: the program, the weekly goal and the reminders all start from them.
struct TrainingDaysStepView: View {
    @Bindable var model: OnboardingViewModel
    @Environment(\.locale) private var locale

    var body: some View {
        let days = model.trainingDays
        OnboardingPage(title: "onboarding.frequency.title", subtitle: "onboarding.frequency.subtitle") {
            Text("onboarding.frequency.days \(days.count)")
                .dsHero(size: 88, weight: .black)
                .foregroundStyle(DSColor.textPrimary)
                .contentTransition(.numericText(value: Double(days.count)))
                .dsAnimation(DSMotion.move, value: days.count)
                .accessibilityIdentifier("onboarding-frequency-value")
            WeekdayPicker(selection: days, idPrefix: "onboarding-day") { model.setTrainingDay($0, $1) }
        }
    }
}

// MARK: Focus

/// Up to three muscles, picked on the body. The program gives them more sets.
struct FocusStepView: View {
    @Bindable var model: OnboardingViewModel

    var body: some View {
        OnboardingPage(title: "onboarding.focus.title", subtitle: "onboarding.focus.subtitle") {
            FocusMusclePicker(selection: model.focusMuscles) { model.toggleFocus($0) }
        }
    }
}

/// The figure and the names of what is picked. `toggle` answers whether there was room.
struct FocusMusclePicker: View {
    let selection: [String]
    let toggle: (String) -> Bool
    @Environment(\.locale) private var locale
    @State private var isFull = false

    private var muscles: [Muscle] { selection.compactMap(Muscle.init(rawValue:)) }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            AnatomyFigureView(picked: Set(muscles)) { pick($0) }
                .frame(maxWidth: 380)
                .frame(maxWidth: .infinity)
            if muscles.isEmpty {
                Text("onboarding.focus.empty").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                    .frame(minHeight: HitTarget.minimum, alignment: .leading)
            } else {
                FlowLayout(spacing: Spacing.sm) {
                    ForEach(muscles, id: \.self) { muscle in chip(muscle) }
                }
            }
            Text("onboarding.focus.full \(FocusRules.maximumMuscles)").font(DSFont.footnote).foregroundStyle(DSColor.warning)
                .opacity(isFull ? 1 : 0)
                .accessibilityHidden(!isFull)
        }
        .dsAnimation(DSMotion.state, value: selection)
        .dsAnimation(DSMotion.state, value: isFull)
    }

    private func pick(_ muscle: Muscle) {
        // No program trains the neck on its own.
        guard muscle != .neck else { return }
        isFull = !toggle(muscle.rawValue)
        Haptics.play(isFull ? .warning : .selection)
    }

    private func chip(_ muscle: Muscle) -> some View {
        Button { pick(muscle) } label: {
            HStack(spacing: Spacing.xs) {
                Text(verbatim: muscle.localizedName(locale: locale))
                Image(systemName: "xmark").font(DSFont.caption.weight(.bold)).accessibilityHidden(true)
            }
            .font(DSFont.callout.weight(.semibold))
            .foregroundStyle(DSColor.onAccent)
            .padding(.horizontal, Spacing.md)
            .frame(minHeight: HitTarget.minimum)
            .background(DSColor.accentFill, in: DSButtonShape())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityHint("onboarding.focus.remove")
        .accessibilityIdentifier("focus-chip-\(muscle.rawValue)")
    }
}

// MARK: Limitations

/// Where it hurts, touched on the body or by name. "None" is the answer until something is picked.
struct LimitationsStepView: View {
    @Bindable var model: OnboardingViewModel
    @FocusState private var noteFocused: Bool

    var body: some View {
        OnboardingPage(title: "onboarding.limits.title", subtitle: "onboarding.limits.subtitle") {
            VStack(alignment: .leading, spacing: Spacing.md) {
                JointFigure(selection: model.draft.limitations) { area in
                    Haptics.play(.selection)
                    withMotion(DSMotion.state) { model.toggleLimitation(area) }
                }
                .frame(maxWidth: 290)
                .frame(maxWidth: .infinity)
                FlowLayout(spacing: Spacing.sm) {
                    chip("onboarding.limits.none", isOn: model.draft.noLimitations, id: "none") {
                        noteFocused = false
                        if !model.draft.noLimitations { model.toggleNoLimitations() }
                    }
                    ForEach(BodyLimitation.allCases, id: \.self) { area in
                        chip(LimitationNames.title(area), isOn: model.draft.limitations.contains(area), id: area.rawValue) {
                            model.toggleLimitation(area)
                        }
                    }
                }
                note
            }
        }
    }

    private func chip(_ title: LocalizedStringKey, isOn: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.play(.selection)
            withMotion(DSMotion.state, action)
        } label: {
            Text(title).font(DSFont.callout.weight(.semibold))
                .foregroundStyle(isOn ? DSColor.background : DSColor.textPrimary)
                .padding(.horizontal, Spacing.md)
                .frame(minHeight: HitTarget.minimum)
                .background(isOn ? DSColor.textPrimary : DSColor.surfaceRaised, in: DSButtonShape())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("onboarding-limits-\(id)")
    }

    private var note: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
        return TextField("", text: $model.limitationNote, prompt: Text("onboarding.limits.note").foregroundStyle(DSColor.textTertiary), axis: .vertical)
            .lineLimit(1...4)
            .focused($noteFocused)
            .font(DSFont.body)
            .foregroundStyle(DSColor.textPrimary)
            .padding(Spacing.md)
            .background(DSColor.surfaceRaised, in: shape)
            .overlay(shape.strokeBorder(noteFocused ? DSColor.accent : DSColor.separator, lineWidth: noteFocused ? 2 : 1))
            .accessibilityLabel("onboarding.limits.note")
            .accessibilityIdentifier("onboarding-limits-note")
    }
}

enum LimitationNames {
    static func title(_ area: BodyLimitation) -> LocalizedStringKey {
        switch area {
        case .shoulder: "onboarding.limits.shoulder"
        case .lowerBack: "onboarding.limits.lowerBack"
        case .knee: "onboarding.limits.knee"
        case .elbow: "onboarding.limits.elbow"
        case .wrist: "onboarding.limits.wrist"
        case .hip: "onboarding.limits.hip"
        }
    }
}

/// The anatomy figure with a point on every joint that can be named. The names below it say the same to VoiceOver.
private struct JointFigure: View {
    let selection: [BodyLimitation]
    let onSelect: (BodyLimitation) -> Void

    /// Fractions of one side of the figure (`anatomy_front_base` / `anatomy_back_base`).
    private static let front: [(area: BodyLimitation, point: UnitPoint)] = [
        (.shoulder, UnitPoint(x: 0.31, y: 0.205)), (.shoulder, UnitPoint(x: 0.71, y: 0.2)),
        (.elbow, UnitPoint(x: 0.235, y: 0.342)), (.elbow, UnitPoint(x: 0.765, y: 0.338)),
        (.wrist, UnitPoint(x: 0.13, y: 0.468)), (.wrist, UnitPoint(x: 0.87, y: 0.468)),
        (.hip, UnitPoint(x: 0.35, y: 0.475)), (.hip, UnitPoint(x: 0.625, y: 0.47)),
        (.knee, UnitPoint(x: 0.405, y: 0.727)), (.knee, UnitPoint(x: 0.572, y: 0.728)),
    ]
    private static let back: [(area: BodyLimitation, point: UnitPoint)] = [(.lowerBack, UnitPoint(x: 0.462, y: 0.395))]

    var body: some View {
        AnatomyFigureView(intensities: [:])
            .overlay {
                GeometryReader { proxy in
                    let width = (proxy.size.width - Spacing.sm) / 2
                    points(Self.front, width: width, height: proxy.size.height)
                    points(Self.back, width: width, height: proxy.size.height).offset(x: width + Spacing.sm)
                }
            }
            .accessibilityHidden(true)
    }

    private func points(_ joints: [(area: BodyLimitation, point: UnitPoint)], width: CGFloat, height: CGFloat) -> some View {
        ForEach(joints.indices, id: \.self) { index in
            let joint = joints[index], isOn = selection.contains(joint.area)
            Circle()
                .fill(isOn ? DSColor.warning : Color.black.opacity(0.35))
                .overlay(Circle().strokeBorder(.white.opacity(isOn ? 1 : 0.75), lineWidth: 2))
                .frame(width: isOn ? 24 : 16, height: isOn ? 24 : 16)
                .frame(width: HitTarget.minimum, height: HitTarget.minimum)
                .contentShape(Circle())
                .onTapGesture { onSelect(joint.area) }
                .position(x: joint.point.x * width, y: joint.point.y * height)
        }
    }
}
