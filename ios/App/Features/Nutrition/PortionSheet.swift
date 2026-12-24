import DataKit
import DesignSystem
import SwiftUI

/// The steps of a portion ruler: grams when the food has them, quarters of a serving when it does not.
struct PortionScale: Equatable {
    /// Grams of one serving; nil when unknown.
    let grams: Double?
    let step: Double
    let ticks: ClosedRange<Int>
    /// One serving, as it was offered.
    let start: Int

    init(grams: Double?) {
        if let grams, grams > 0 {
            self.grams = grams
            // Oil and nuts are weighed to the gram, a plate of rice is not.
            step = grams <= 40 ? 1 : 5
            start = max(1, Int((grams / step).rounded()))
            ticks = 1...max(start * 5, Int(200 / step))
        } else {
            self.grams = nil
            step = 0.25
            start = 4
            ticks = 1...20
        }
    }

    var majorEvery: Int { grams == nil ? 4 : 10 }

    /// The amounts one touch away.
    static let servings: [Double] = [0.5, 1, 1.5, 2]

    /// Whole servings are taken exactly: 118 g stays 118 g although the ruler stands on 120.
    func factor(_ tick: Int) -> Double {
        // One serving first: half of a small one may stand on the same tick.
        if let serving = [1, 0.5, 1.5, 2].first(where: { self.tick(factor: $0) == tick }) { return serving }
        return Double(tick) * step / (grams ?? 1)
    }

    func tick(factor: Double) -> Int {
        guard factor != 1 else { return start }
        return min(max(Int((factor * (grams ?? 1) / step).rounded()), ticks.lowerBound), ticks.upperBound)
    }

    func label(_ tick: Int, locale: Locale) -> String {
        guard let grams else {
            return "\((Double(tick) * step).formatted(.number.precision(.fractionLength(0...2)).locale(locale))) ×"
        }
        return "\(Int((grams * factor(tick)).rounded())) g"
    }
}

/// How much of a food: drag the ruler, or touch half, one, one and a half, two servings.
struct PortionRuler: View {
    let scale: PortionScale
    let tick: Int
    let set: (Int) -> Void
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(spacing: Spacing.md) {
            Text(verbatim: scale.label(tick, locale: locale)).font(DSFont.numericLarge).foregroundStyle(DSColor.textPrimary)
                .contentTransition(.numericText(value: Double(tick)))
                .dsAnimation(DSMotion.press, value: tick)
                .accessibilityIdentifier("portion-value")
            RulerDial(
                tick: Binding(get: { tick }, set: { set($0) }), in: scale.ticks, majorEvery: scale.majorEvery, value: scale.label(tick, locale: locale)
            ) { mark in
                scale.grams == nil ? "\(mark / 4)" : "\(Int(Double(mark) * scale.step))"
            }
            // A touch on a serving moves the ruler too.
            .id(jumps)
            .accessibilityLabel("nutrition.portion.title")
            .accessibilityIdentifier("portion-ruler")
            HStack(spacing: Spacing.sm) {
                ForEach(PortionScale.servings, id: \.self) { serving in
                    let isOn = scale.tick(factor: serving) == tick
                    Button {
                        Haptics.play(.selection)
                        set(scale.tick(factor: serving))
                        jumps += 1
                    } label: {
                        Text(verbatim: "\(serving.formatted(.number.locale(locale))) ×").font(DSFont.subheadline.weight(.semibold))
                            .lineLimit(1).minimumScaleFactor(0.5)
                            .foregroundStyle(isOn ? DSColor.onAccent : DSColor.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                            .background(isOn ? DSColor.accentFill : DSColor.surfaceRaised, in: DSButtonShape())
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                    .accessibilityIdentifier("portion-\(serving)")
                }
            }
        }
    }

    @State private var jumps = 0
}

/// Opened by touching a food in the list: the amount first, the calories follow the finger.
struct PortionSheet: View {
    let food: FoodEntryInput
    let onAdd: (FoodEntryInput) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var tick: Int
    @State private var isAdded = false
    private let scale: PortionScale

    init(food: FoodEntryInput, onAdd: @escaping (FoodEntryInput) -> Void) {
        self.food = food
        self.onAdd = onAdd
        scale = PortionScale(grams: food.grams)
        _tick = State(initialValue: scale.start)
    }

    private var portion: FoodEntryInput { food.scaled(by: scale.factor(tick)) }

    var body: some View {
        let portion = portion
        ScrollView {
            VStack(spacing: Spacing.lg) {
                VStack(spacing: Spacing.xs) {
                    Text(verbatim: food.name).font(DSFont.title).foregroundStyle(DSColor.textPrimary).multilineTextAlignment(.center)
                        .accessibilityAddTraits(.isHeader)
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
                        Text(verbatim: "\(Int(portion.calories.rounded()))").dsHero(.stage)
                            .contentTransition(.numericText(value: portion.calories))
                            .dsAnimation(DSMotion.press, value: tick)
                        Text("nutrition.unit.kcal").font(DSFont.headline).foregroundStyle(DSColor.textSecondary)
                    }
                    .foregroundStyle(DSColor.textPrimary)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("portion-calories")
                    MacroLine(protein: portion.proteinG, carbs: portion.carbsG, fat: portion.fatG)
                        .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                }
                PortionRuler(scale: scale, tick: tick) { tick = $0 }
                PrimaryButton("nutrition.addfood.add", systemImage: "plus") {
                    // The sheet takes a moment to leave: a second touch must not add a second plate.
                    guard !isAdded else { return }
                    isAdded = true
                    onAdd(portion)
                    dismiss()
                }
                .accessibilityIdentifier("portion-add")
            }
            .padding(Spacing.lg)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(DSColor.background.ignoresSafeArea())
        .presentationDetents([.height(450), .large])
        .presentationDragIndicator(.visible)
        .screenIdentifier("portion")
    }
}

/// "Banana added — Undo", for a few seconds.
struct FoodUndoBar: View {
    let undo: FoodUndo
    let model: NutritionModel

    var body: some View {
        HStack(spacing: Spacing.md) {
            Image(systemName: undo.isAddition ? "checkmark.circle.fill" : "trash.fill")
                .foregroundStyle(undo.isAddition ? DSColor.success : DSColor.textSecondary).accessibilityHidden(true)
            Text(undo.hasFailed ? "nutrition.undo.failed" : undo.isAddition ? "nutrition.undo.added \(undo.name)" : "nutrition.undo.deleted \(undo.name)")
                .font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary).lineLimit(2)
            Spacer(minLength: 0)
            Button {
                Haptics.play(.light)
                Task { await model.takeBack() }
            } label: {
                Text("workout.undo").font(DSFont.headline).foregroundStyle(DSColor.accent)
                    .frame(minWidth: HitTarget.minimum, minHeight: HitTarget.minimum).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("food-undo")
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.xs)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .padding(.horizontal, Spacing.md)
        .padding(.bottom, Spacing.xs)
        .task(id: undo.id) {
            try? await Task.sleep(for: .seconds(max(0, undo.expiresAt.timeIntervalSinceNow)))
            if !Task.isCancelled, model.undo?.id == undo.id { model.undo = nil }
        }
        .accessibilityElement(children: .contain)
    }
}
