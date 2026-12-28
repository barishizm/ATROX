import DataKit
import DesignSystem
import SwiftUI

/// Calories and macros typed in by the person, for example from a dietitian. Below the safe amount it does not save, and says why.
struct TypedTargetView: View {
    let model: NutritionModel
    let input: EnergyPlanner.Input
    let beforeSaving: () async -> Void
    let onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    private let start: NutritionTargetValues
    @State private var calories: Double
    @State private var protein: Double
    @State private var carbs: Double
    @State private var fat: Double
    @State private var saving = false
    @State private var failed = false
    @FocusState private var focus: String?

    /// Opens on the numbers in use, or on the calculated ones.
    init(
        model: NutritionModel, start: NutritionTargetValues, input: EnergyPlanner.Input, beforeSaving: @escaping () async -> Void,
        onSaved: @escaping () -> Void
    ) {
        self.model = model
        self.input = input
        self.beforeSaving = beforeSaving
        self.onSaved = onSaved
        let seed = model.target?.mode == .manual ? model.target?.values ?? start : start
        self.start = seed
        _calories = State(initialValue: Double(seed.calories))
        _protein = State(initialValue: Double(seed.proteinG))
        _carbs = State(initialValue: Double(seed.carbsG))
        _fat = State(initialValue: Double(seed.fatG))
    }

    private var values: NutritionTargetValues {
        .init(calories: Int(calories), proteinG: Int(protein), carbsG: Int(carbs), fatG: Int(fat))
    }

    private var floor: Int { EnergyPlanner.floor(input) }
    private var floorReason: LocalizedStringKey {
        if input.ageYears < EnergyPlanner.adultAge { return "nutrition.target.floor.minor \(floor)" }
        return EnergyPlanner.allowsLoss(input) ? "nutrition.target.floor \(floor)" : "nutrition.target.floor.light \(floor)"
    }
    private var isTooLow: Bool { Int(calories) < floor }
    private var macroCalories: Double { protein * 4 + carbs * 4 + fat * 9 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.md) {
                    Card { NumberField(title: "nutrition.manual.calories", value: $calories, unit: "kcal", maximum: 10_000, focus: ($focus, "calories")) }
                    if isTooLow {
                        Label {
                            Text(floorReason)
                                .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: "heart.text.square")
                        }
                        .font(DSFont.footnote).foregroundStyle(DSColor.textPrimary)
                        .accessibilityIdentifier("typed-floor")
                    }
                    Card {
                        VStack {
                            NumberField(title: "nutrition.macro.protein", value: $protein, unit: "g", maximum: 1000, focus: ($focus, "protein"))
                            NumberField(title: "nutrition.macro.carbs", value: $carbs, unit: "g", maximum: 2000, focus: ($focus, "carbs"))
                            NumberField(title: "nutrition.macro.fat", value: $fat, unit: "g", maximum: 1000, focus: ($focus, "fat"))
                        }
                    }
                    AdaptiveRow(alignment: .center, spacing: Spacing.xs) {
                        Text(verbatim: "\(Int(macroCalories.rounded())) / \(Int(calories)) kcal")
                        Text("nutrition.target.macrosum")
                    }
                    .font(DSFont.footnote)
                    .foregroundStyle(abs(macroCalories - calories) > calories * 0.1 ? DSColor.warning : DSColor.textSecondary)
                    SecondaryButton("nutrition.target.suggest", systemImage: "wand.and.stars", action: suggest)
                    if failed { Text("nutrition.save.failed").font(DSFont.footnote).foregroundStyle(DSColor.error) }
                    PrimaryButton("nutrition.target.use", systemImage: "checkmark", isLoading: saving, action: save)
                        .disabled(isTooLow)
                        .accessibilityIdentifier("typed-use")
                }
                .padding(Spacing.md)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(DSColor.background.ignoresSafeArea())
            .navigationTitle("nutrition.target.title")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardSteps(["calories", "protein", "carbs", "fat"], focus: $focus)
            .toolbar {
                DSToolbarItem(placement: .cancellationAction) { Button("common.cancel") { dismiss() } }
            }
        }
        // Typed numbers are not lost to a stray swipe.
        .interactiveDismissDisabled(values != start)
        .screenIdentifier("typed-target")
    }

    private func suggest() {
        let maintenance = EnergyPlanner.plan(for: input, wanting: .init(direction: .maintain)).maintenance
        let macros = EnergyPlanner.macros(calories: Int(calories), input: input, losing: calories < maintenance - 50)
        protein = Double(macros.proteinG)
        carbs = Double(macros.carbsG)
        fat = Double(macros.fatG)
    }

    private func save() {
        saving = true
        failed = false
        Task {
            await beforeSaving()
            let saved = await model.useTyped(values, input: input)
            saving = false
            guard saved else { failed = true; return Haptics.play(.error) }
            Haptics.play(.success)
            dismiss()
            onSaved()
        }
    }
}
