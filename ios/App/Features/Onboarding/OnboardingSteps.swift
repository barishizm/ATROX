import DataKit
import DesignSystem
import SwiftUI

// MARK: Name

struct NameStepView: View {
    @Bindable var model: OnboardingViewModel
    @FocusState private var isFocused: Bool

    var body: some View {
        OnboardingPage(title: "onboarding.name.title") {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                TextField("", text: $model.firstName, prompt: Text("onboarding.name.first").foregroundStyle(DSColor.textTertiary))
                    .textContentType(.givenName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.continue)
                    .textLimit(OnboardingRules.nameLimit, $model.firstName)
                    .onSubmit { Task { await model.advance() } }
                    .focused($isFocused)
                    .font(DSFont.numericLarge)
                    .foregroundStyle(DSColor.textPrimary)
                    .frame(minHeight: HitTarget.button)
                    .accessibilityLabel("onboarding.name.first")
                    .accessibilityIdentifier("onboarding-first-name")
                Rectangle().fill(isFocused ? DSColor.accent : DSColor.separator).frame(height: 2)
                    .dsAnimation(DSMotion.state, value: isFocused)
                    .accessibilityHidden(true)
            }
        }
        .task { isFocused = true }
    }
}

// MARK: Birth date

struct BirthDateStepView: View {
    @Bindable var model: OnboardingViewModel

    var body: some View {
        OnboardingPage(title: "onboarding.birth.title", subtitle: "onboarding.birth.subtitle") {
            VStack(spacing: Spacing.sm) {
                Text("onboarding.birth.age \(model.ageForDisplay)")
                    .dsHero(.stage)
                    .foregroundStyle(DSColor.textPrimary)
                    .contentTransition(.numericText(value: Double(model.ageForDisplay)))
                    .dsAnimation(DSMotion.move, value: model.ageForDisplay)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("onboarding-age")
                DatePicker(
                    "onboarding.birth.title",
                    selection: Binding(get: { model.birthDateForDisplay }, set: { model.setBirthDate($0) }),
                    in: model.birthDateRange,
                    displayedComponents: .date
                )
                .datePickerStyle(.wheel)
                .labelsHidden()
                .frame(maxWidth: .infinity)
                .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
                .accessibilityIdentifier("onboarding-birth-date")
            }
        }
    }
}

/// Shown for under-16 users. Nothing has been saved.
struct UnderAgeView: View {
    let changeDate: @MainActor () -> Void
    /// The way out for someone under 16 who does not want to correct the date (D036).
    var signOut: (@MainActor () -> Void)?
    /// The account was made before the question about age: it can be deleted right here (App Review 5.1.1(v)).
    var deleteAccount: (@MainActor () -> Void)?

    var body: some View {
        VStack(spacing: Spacing.lg) {
            Spacer()
            Image(systemName: "heart.circle")
                .font(DSFont.icon(.huge, weight: .regular))
                .foregroundStyle(DSColor.textSecondary)
                .accessibilityHidden(true)
            Text("onboarding.blocked.title")
                .font(DSFont.title)
                .foregroundStyle(DSColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("onboarding.blocked.message")
                .font(DSFont.subheadline)
                .foregroundStyle(DSColor.textSecondary)
                .multilineTextAlignment(.center)
            Spacer()
            SecondaryButton("onboarding.blocked.change") { changeDate() }
                .accessibilityIdentifier("onboarding-blocked-change")
            if let signOut {
                Button("account.signOut", action: signOut)
                    .font(DSFont.subheadline)
                    .foregroundStyle(DSColor.textSecondary)
                    .frame(minHeight: HitTarget.minimum)
                    .accessibilityIdentifier("onboarding-blocked-signout")
            }
            if let deleteAccount {
                Button("account.delete.title", role: .destructive, action: deleteAccount)
                    .font(DSFont.subheadline)
                    .foregroundStyle(DSColor.error)
                    .frame(minHeight: HitTarget.minimum)
                    .accessibilityIdentifier("onboarding-blocked-delete")
            }
        }
        .padding(Spacing.lg)
        .frame(maxWidth: 520)
        .accessibilityIdentifier("onboarding-blocked")
    }
}

// MARK: Sex

struct SexStepView: View {
    @Bindable var model: OnboardingViewModel
    let answered: () -> Void

    var body: some View {
        OnboardingPage(title: "onboarding.sex.title") {
            SexSquareCards(
                selection: model.draft.sex == .unspecified ? nil : model.draft.sex,
                idPrefix: "onboarding-sex"
            ) {
                model.setSex($0)
                answered()
            }
            Button {
                Haptics.play(.selection)
                model.setSex(.unspecified)
                answered()
            } label: {
                HStack(spacing: Spacing.sm) {
                    if model.draft.declinesSex == true { Image(systemName: "checkmark").accessibilityHidden(true) }
                    Text("onboarding.sex.unspecified")
                }
                .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                .frame(maxWidth: .infinity, minHeight: HitTarget.button)
                .background(DSColor.surfaceRaised, in: DSButtonShape())
                .overlay(DSButtonShape().strokeBorder(model.draft.declinesSex == true ? DSColor.accent : DSColor.separator, lineWidth: 1))
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityAddTraits(model.draft.declinesSex == true ? .isSelected : [])
            .accessibilityIdentifier("onboarding-sex-unspecified")
            Text("onboarding.sex.why")
                .font(DSFont.footnote)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(DSColor.textSecondary)
                .accessibilityIdentifier("onboarding-sex-why")
        }
    }
}

// MARK: Height and weight

/// Two rulers and their numbers. The unit follows the region of the phone and changes with one touch.
struct BodyStepView: View {
    @Environment(\.locale) private var locale
    @Bindable var model: OnboardingViewModel

    private var isMetric: Bool { model.draft.unitSystem == .metric }
    private var scale: BodyScale { BodyScale(system: model.draft.unitSystem) }

    var body: some View {
        OnboardingPage(title: "onboarding.body.title") {
            units
            measure(
                "onboarding.body.height", value: heightText, tick: scale.heightTick(cm: model.draft.heightCm), in: scale.heightTicks,
                majorEvery: scale.heightMajorEvery, id: "onboarding-height", mark: scale.heightMark
            ) { model.setHeight(cm: scale.heightCm($0)) }
            measure(
                "onboarding.body.weight", value: weightText, tick: scale.weightTick(kg: model.draft.weightKg), in: scale.weightTicks,
                majorEvery: scale.weightMajorEvery, id: "onboarding-weight", mark: scale.weightMark
            ) { model.setWeight(kg: scale.weightKg($0)) }
            if model.isHealthAvailable { healthShortcut }
        }
        .alert(
            "onboarding.body.health.confirm.title",
            isPresented: Binding(
                get: { model.healthSuggestion != nil },
                set: { if !$0 { model.dismissHealthSuggestion() } }
            )
        ) {
            Button("onboarding.body.health.confirm.use") { model.applyHealthSuggestion() }
            Button("onboarding.body.health.confirm.cancel", role: .cancel) {}
        } message: {
            Text(verbatim: healthSummary)
        }
    }

    private var units: some View {
        HStack(spacing: Spacing.sm) {
            unit(.metric, "cm · kg", label: "onboarding.units.metric")
            unit(.imperial, "ft · lb", label: "onboarding.units.imperial")
        }
    }

    private func unit(_ system: UnitSystem, _ title: String, label: LocalizedStringKey) -> some View {
        let isSelected = model.draft.unitSystem == system
        return Button {
            Haptics.play(.selection)
            withMotion(DSMotion.state) { model.setUnitSystem(system) }
        } label: {
            Text(verbatim: title).font(DSFont.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(isSelected ? DSColor.background : DSColor.textPrimary)
                .padding(.horizontal, Spacing.md)
                .frame(minHeight: HitTarget.minimum)
                .background(isSelected ? DSColor.textPrimary : DSColor.surfaceRaised, in: DSButtonShape())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("onboarding-units-\(system.rawValue)")
    }

    private var heightText: String {
        LengthFormat.string(centimeters: model.draft.heightCm, unit: isMetric ? .centimeters : .feetInches, locale: locale)
    }

    private var weightText: String {
        WeightFormat.string(kilograms: model.draft.weightKg, unit: isMetric ? .kilograms : .pounds, locale: locale)
    }

    private func measure(
        _ title: LocalizedStringKey, value: String, tick: Int, in ticks: ClosedRange<Int>, majorEvery: Int, id: String,
        mark: @escaping (Int) -> String, set: @escaping (Int) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(DSFont.headline).foregroundStyle(DSColor.textSecondary)
                Spacer(minLength: Spacing.sm)
                Text(verbatim: value).dsHero(.number).foregroundStyle(DSColor.textPrimary)
                    .contentTransition(.numericText(value: Double(tick)))
                    .dsAnimation(DSMotion.press, value: tick)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .accessibilityIdentifier("\(id)-value")
            }
            RulerDial(tick: Binding(get: { tick }, set: { set($0) }), in: ticks, majorEvery: majorEvery, value: value, label: mark)
                // Another unit is another ruler.
                .id(isMetric)
                .padding(.horizontal, -Spacing.lg)
                .accessibilityLabel(title)
                .accessibilityIdentifier(id)
        }
    }

    /// Apple Health shortcut (P023): permission is asked only when this is pressed; the user confirms what is found.
    @ViewBuilder private var healthShortcut: some View {
        SecondaryButton("onboarding.body.health", systemImage: "heart.text.square") {
            Task { await model.requestHealthSuggestion() }
        }
        .disabled(model.isReadingHealth)
        .accessibilityIdentifier("onboarding-health")
        if model.healthFoundNothing {
            Text("onboarding.body.health.empty").font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
                .accessibilityIdentifier("onboarding-health-empty")
        }
    }

    private var healthSummary: String {
        guard let found = model.healthSuggestion else { return "" }
        var lines: [String] = []
        if let height = found.heightCm {
            let unit: LengthUnit = isMetric ? .centimeters : .feetInches
            lines.append(LocalizedText.text("onboarding.body.height", locale: locale) + ": "
                + LengthFormat.string(centimeters: height, unit: unit, locale: locale))
        }
        if let weight = found.weightKg {
            let unit: WeightUnit = isMetric ? .kilograms : .pounds
            lines.append(LocalizedText.text("onboarding.body.weight", locale: locale) + ": "
                + WeightFormat.string(kilograms: weight, unit: unit, locale: locale))
        }
        if let birthDate = found.birthDate {
            lines.append(LocalizedText.text("onboarding.body.health.birth", locale: locale) + ": "
                + birthDate.formatted(.dateTime.day().month().year().locale(locale)))
        }
        if let sex = found.sex {
            lines.append(LocalizedText.text("onboarding.body.health.sex", locale: locale) + ": "
                + LocalizedText.text(sex == .male ? "onboarding.sex.male" : "onboarding.sex.female", locale: locale))
        }
        return lines.joined(separator: "\n")
    }
}

/// Ticks of the two rulers in the person's unit: whole centimetres and half kilos, or whole inches and pounds.
struct BodyScale: Equatable {
    let system: UnitSystem

    private var isMetric: Bool { system == .metric }

    var heightTicks: ClosedRange<Int> { isMetric ? 100...250 : 40...98 }
    var heightMajorEvery: Int { isMetric ? 5 : 6 }

    func heightTick(cm: Double) -> Int {
        clamped(isMetric ? cm : LengthFormat.inches(fromCentimeters: cm), to: heightTicks)
    }

    func heightCm(_ tick: Int) -> Double {
        isMetric ? Double(tick) : LengthFormat.centimeters(feet: tick / 12, inches: tick % 12)
    }

    func heightMark(_ tick: Int) -> String {
        if isMetric { return "\(tick)" }
        return tick.isMultiple(of: 12) ? "\(tick / 12)′" : "\(tick / 12)′\(tick % 12)″"
    }

    var weightTicks: ClosedRange<Int> { isMetric ? 60...600 : 67...661 }
    var weightMajorEvery: Int { 10 }

    func weightTick(kg: Double) -> Int {
        clamped(isMetric ? kg * 2 : WeightUnit.pounds.value(fromKilograms: kg), to: weightTicks)
    }

    func weightKg(_ tick: Int) -> Double {
        isMetric ? Double(tick) / 2 : WeightUnit.pounds.kilograms(from: Double(tick))
    }

    func weightMark(_ tick: Int) -> String { "\(isMetric ? tick / 2 : tick)" }

    private func clamped(_ value: Double, to range: ClosedRange<Int>) -> Int {
        min(max(Int(value.rounded()), range.lowerBound), range.upperBound)
    }
}
