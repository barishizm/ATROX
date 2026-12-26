import DataKit
import DesignSystem
import SwiftUI

/// Today's water goal: what it is made of, the answers behind it, and the way to set it by hand.
struct WaterGoalSheet: View {
    let model: NutritionModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.openURL) private var openURL
    /// The person's own goal in steps of 100 ml.
    @State private var tick: Int

    private static let step = 100.0
    private static let ticks = Int(WaterPlanner.customRange.lowerBound / step)...Int(WaterPlanner.customRange.upperBound / step)
    private static let legal = URL(string: "https://weatherkit.apple.com/legal-attribution.html")

    init(model: NutritionModel) {
        self.model = model
        _tick = State(initialValue: Self.tick(model.todaysWaterGoalMl))
    }

    private static func tick(_ ml: Double) -> Int { min(max(Int((ml / step).rounded()), ticks.lowerBound), ticks.upperBound) }

    private var unit: WaterUnit { WaterUnit(weightUnit: model.profile?.weightUnit) }
    private func amount(_ ml: Double) -> String { unit.total(ml: ml, locale: locale) }
    private var isCustom: Bool { model.customWaterGoalMl != nil }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.lg) {
                    Text(verbatim: amount(model.todaysWaterGoalMl)).dsHero(.stage).foregroundStyle(DSColor.textPrimary)
                        .contentTransition(.numericText(value: model.todaysWaterGoalMl))
                        .dsAnimation(DSMotion.move, value: model.todaysWaterGoalMl)
                        .accessibilityIdentifier("water-goal-total")
                    if isCustom { ruler } else if let plan = model.waterPlan { parts(plan) }
                    // Closures, not the methods themselves: Swift 6.3.3 (the compiler of CI) crashes on a method given to a Binding.
                    Toggle("nutrition.water.custom", isOn: Binding(get: { isCustom }, set: { setCustom($0) }))
                        .font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary).tint(DSColor.accent)
                        .frame(minHeight: HitTarget.minimum)
                        .accessibilityIdentifier("water-goal-custom")
                    Text("nutrition.water.advice").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(Spacing.md)
            }
            .background(DSColor.sheet.ignoresSafeArea())
            .navigationTitle("nutrition.water.goal.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                DSToolbarItem(placement: .confirmationAction, role: .primary) { Button("nutrition.calendar.done") { dismiss() } }
            }
        }
        .flatSheet([.large])
        .screenIdentifier("water-goal-sheet")
    }

    // MARK: Own goal

    private var ruler: some View {
        RulerDial(tick: $tick, in: Self.ticks, majorEvery: 5, value: amount(Double(tick) * Self.step)) {
            unit.dial(ml: Double($0) * Self.step, locale: locale)
        }
        .accessibilityLabel("nutrition.water.goal.title")
        .onChange(of: tick) { model.setCustomWaterGoal(Double(tick) * Self.step) }
    }

    private func setCustom(_ isOn: Bool) {
        withMotion(DSMotion.move) {
            if isOn {
                tick = Self.tick(model.todaysWaterGoalMl)
                model.setCustomWaterGoal(Double(tick) * Self.step)
            } else {
                model.setCustomWaterGoal(nil)
            }
        }
    }

    // MARK: Calculated goal

    private func parts(_ plan: WaterPlan) -> some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            VStack(spacing: 0) {
                row("figure.stand", "nutrition.water.part.body", detail: bodyDetail, ml: plan.baseMl)
                if model.canChooseWaterEveryday { everydayPicker }
                Divider().overlay(DSColor.separator)
                row("dumbbell.fill", "nutrition.water.part.training", detail: trainingDetail, ml: plan.trainingMl, sign: true)
                Divider().overlay(DSColor.separator)
                weather(plan)
            }
            .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.xs)
            .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            if plan.isLimited {
                Text("nutrition.water.limited \(amount(WaterPlanner.mostMl))").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
        }
    }

    private func row(_ symbol: String, _ title: LocalizedStringKey, detail: Text, ml: Double?, sign: Bool = false) -> some View {
        HStack(spacing: Spacing.md) {
            Image(systemName: symbol).font(DSFont.icon(.regular)).foregroundStyle(DSColor.nutritionWater)
                .frame(width: Spacing.lg).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title).font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                detail.font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let ml {
                Text(verbatim: (sign && ml > 0 ? "+" : "") + amount(ml)).font(DSFont.headline).monospacedDigit()
                    .foregroundStyle(sign && ml == 0 ? DSColor.textTertiary : DSColor.textPrimary)
                    .contentTransition(.numericText(value: ml))
            }
        }
        .padding(.vertical, Spacing.sm).frame(minHeight: HitTarget.button)
        .accessibilityElement(children: .combine)
    }

    private var bodyDetail: Text {
        guard let profile = model.profile, let weight = profile.weightKg else { return Text("nutrition.water.part.body.noweight") }
        let kilos = Text(verbatim: WeightFormat.string(kilograms: weight, unit: profile.weightUnit, locale: locale))
        return model.canChooseWaterEveryday ? kilos : Text("\(kilos) · \(Text(model.waterEveryday.titleKey))")
    }

    private var trainingDetail: Text {
        let minutes = Int((model.profile?.todaysExercise ?? []).reduce(0) { $0 + $1.minutes }.rounded())
        return minutes > 0 ? Text("nutrition.water.part.training.minutes \(minutes)") : Text("nutrition.water.part.training.none")
    }

    private var everydayPicker: some View {
        Menu {
            Picker("nutrition.plan.movement.title", selection: Binding(get: { model.waterEveryday }, set: { model.setWaterEveryday($0) })) {
                ForEach(ActivityLevel.asked, id: \.self) { Text($0.titleKey).tag($0) }
            }
        } label: {
            HStack(spacing: Spacing.sm) {
                Text("nutrition.plan.part.everyday").foregroundStyle(DSColor.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(model.waterEveryday.titleKey).fontWeight(.semibold).foregroundStyle(DSColor.accent)
                Image(systemName: "chevron.up.chevron.down").foregroundStyle(DSColor.accent).accessibilityHidden(true)
            }
            .font(DSFont.footnote).multilineTextAlignment(.trailing)
            .padding(.leading, Spacing.lg + Spacing.md).frame(minHeight: HitTarget.minimum).contentShape(Rectangle())
        }
        .accessibilityIdentifier("water-goal-everyday")
    }

    // MARK: Weather

    @ViewBuilder
    private func weather(_ plan: WaterPlan) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.sm) {
                row("sun.max.fill", "nutrition.water.part.weather", detail: weatherDetail, ml: model.todaysWeather == nil ? nil : plan.weatherMl, sign: true)
                Toggle("nutrition.water.part.weather", isOn: Binding(get: { model.usesWeather }, set: { setWeather($0) }))
                    .labelsHidden()
                    .accessibilityIdentifier("water-goal-weather")
            }
            if model.weatherProblem == .denied {
                link("nutrition.water.weather.settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            } else if model.weatherProblem == .unavailable {
                link("nutrition.water.weather.retry") { Task { await model.refreshWeather(asking: true) } }
            }
            // Apple asks for its mark and the legal page wherever its weather is shown.
            if model.todaysWeather != nil, let legal = Self.legal {
                HStack(spacing: Spacing.sm) {
                    Text(verbatim: "\u{F8FF} Weather").foregroundStyle(DSColor.textSecondary).accessibilityLabel(Text(verbatim: "Apple Weather"))
                    Link("nutrition.water.weather.legal", destination: legal).foregroundStyle(DSColor.accent)
                }
                .font(DSFont.footnote).padding(.leading, Spacing.lg + Spacing.md).frame(minHeight: HitTarget.minimum)
            }
            Text("nutrition.water.weather.privacy").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                .padding(.leading, Spacing.lg + Spacing.md).padding(.bottom, Spacing.sm)
        }
    }

    private func link(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(title, action: action).font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.accent)
            .padding(.leading, Spacing.lg + Spacing.md).frame(minHeight: HitTarget.minimum)
    }

    private var weatherDetail: Text {
        if model.isLoadingWeather { return Text("nutrition.water.weather.loading") }
        if model.weatherProblem == .denied { return Text("nutrition.water.weather.denied") }
        if model.weatherProblem != nil { return Text("nutrition.water.weather.unavailable") }
        guard let today = model.todaysWeather else { return Text("nutrition.water.weather.off") }
        let degrees = Measurement(value: today.celsius, unit: UnitTemperature.celsius)
            .formatted(.measurement(width: .abbreviated, numberFormatStyle: .number.precision(.fractionLength(0))).locale(locale))
        let humidity = (today.humidityPct / 100).formatted(.percent.precision(.fractionLength(0)).locale(locale))
        return Text("nutrition.water.part.weather.values \(degrees) \(humidity)")
    }

    private func setWeather(_ isOn: Bool) {
        if isOn { Task { await model.turnOnWeather() } } else { withMotion(DSMotion.move) { model.turnOffWeather() } }
    }
}
