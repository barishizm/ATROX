import DataKit
import DesignSystem
import SwiftUI

/// The day's calories as a speedometer: the arc fills towards the target and reddens as it gets there, with what is
/// left in the middle.
struct CalorieGauge: View {
    @Environment(\.diaryTint) private var tint
    @Environment(\.locale) private var locale
    let consumed: Double
    let target: Int?
    var width: CGFloat = 168

    private var lineWidth: CGFloat { width * 0.085 }

    /// What is left is the target minus what was eaten.
    private var allowance: Double { Double(target ?? 0) }

    private var progress: Double {
        guard allowance > 0 else { return 0 }
        return min(max(consumed / allowance, 0), 1)
    }

    var body: some View {
        ZStack {
            GaugeArc().stroke(DSColor.separator, lineWidth: lineWidth)
            GaugeArc().trim(from: 0, to: progress).stroke(heat, lineWidth: lineWidth)
        }
        .padding(lineWidth / 2)
        .frame(width: width, height: width)
        .dsAnimation(DSMotion.draw, value: progress)
        .overlay { reading }
        // The circle is open at the bottom; the empty part takes no room.
        .frame(height: width * 0.86, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("nutrition.ring.a11y"))
        .accessibilityValue(Text(verbatim: target.map { "\(Int(consumed.rounded())) / \($0) kcal" } ?? "\(Int(consumed.rounded())) kcal"))
    }

    /// Plain for most of the way, then warm, then red at the limit. The colour belongs to the place on the arc.
    private var heat: AngularGradient {
        AngularGradient(
            stops: [
                .init(color: tint, location: 0), .init(color: tint, location: 0.5),
                .init(color: DSColor.nearLimit, location: 0.75), .init(color: DSColor.atLimit, location: 0.93),
            ],
            center: .center, startAngle: .degrees(GaugeArc.start), endAngle: .degrees(GaugeArc.start + GaugeArc.sweep)
        )
    }

    private var reading: some View {
        let left = Int((allowance - consumed).rounded())
        let shown = target == nil ? Int(consumed.rounded()) : abs(left)
        let caption: LocalizedStringKey = target == nil ? "nutrition.ring.eaten" : left >= 0 ? "nutrition.ring.left" : "nutrition.ring.over"
        return VStack(spacing: 0) {
            Text(shown, format: .number.locale(locale)).font(DSFont.fitted(width * 0.24)).foregroundStyle(DSColor.textPrimary)
                .contentTransition(.numericText(value: Double(shown)))
            Text(caption).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .dsAnimation(DSMotion.move, value: consumed)
    }
}

/// Three quarters of a circle, open at the bottom. Stroked without caps, so both ends are cut flat.
private struct GaugeArc: Shape {
    /// Degrees clockwise from the right.
    static let start = 135.0
    static let sweep = 270.0

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.addArc(
                center: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2,
                startAngle: .degrees(Self.start), endAngle: .degrees(Self.start + Self.sweep), clockwise: false
            )
        }
    }
}

/// One macro, centred: its name, a thin bar, and the grams eaten against the target.
struct MacroBar: View {
    let title: LocalizedStringKey
    let grams: Double
    let target: Int?
    let tint: Color

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Text(title).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
            GeometryReader { proxy in
                let width = proxy.size.width * min(fraction, 1)
                ZStack(alignment: .leading) {
                    Capsule().fill(DSColor.separator)
                    Capsule().fill(tint).frame(width: fraction > 0 ? max(width, 6) : 0)
                }
                .dsAnimation(DSMotion.draw, value: fraction)
            }
            .frame(height: 6)
            Text(verbatim: target.map { "\(Int(grams.rounded())) / \($0) g" } ?? "\(Int(grams.rounded())) g")
                .font(DSFont.numericSmall).foregroundStyle(DSColor.textPrimary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(Spacing.sm + 4)
        .frame(maxWidth: .infinity)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var fraction: Double {
        guard let target, target > 0 else { return 0 }
        return grams / Double(target)
    }
}

extension MealType {
    var titleKey: LocalizedStringKey {
        switch self {
        case .breakfast: "nutrition.meal.breakfast"
        case .lunch: "nutrition.meal.lunch"
        case .dinner: "nutrition.meal.dinner"
        case .snack: "nutrition.meal.snack"
        }
    }

    /// A photograph for the meal's tile (generated with Higgsfield; see docs/DECISIONS.md).
    var photoName: String { imageName + "Photo" }

    /// A small AI-generated illustration (Higgsfield; see tools/README.md): coffee, pasta, salad, apple.
    var imageName: String {
        switch self {
        case .breakfast: "MealBreakfast"
        case .lunch: "MealLunch"
        case .dinner: "MealDinner"
        case .snack: "MealSnack"
        }
    }
}

extension FoodSource {
    var systemImage: String {
        switch self {
        case .photo: "camera"
        case .text: "text.bubble"
        case .barcode: "barcode"
        case .manual: "fork.knife"  // typed or picked from the list: either way a food, not a form
        }
    }
}

/// A numeric text field for grams / calories. Only typing changes the value: showing a number, rounded for reading, does not.
struct NumberField: View {
    let title: LocalizedStringKey
    @Binding var value: Double
    var unit: String
    var maximum: Double = 20_000
    /// The page's own focus and this field's name in it, where `keyboardSteps` leads from field to field.
    var focus: (page: FocusState<String?>.Binding, id: String)?

    @Environment(\.locale) private var locale
    @State private var text = ""
    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        AdaptiveRow(alignment: .center, spacing: Spacing.sm) {
            Text(title).foregroundStyle(DSColor.textPrimary).accessibilityHidden(true)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack {
                TextField("0", text: $text)
                    .keyboardType(.decimalPad).multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing).focused($focused)
                    .focused(focus?.page, id: focus?.id ?? "")
                    .frame(maxWidth: typeSize.isAccessibilitySize ? 200 : 90)
                    .accessibilityLabel(Text(title))
                    .onChange(of: text) { if focused { value = typed } }
                Text(verbatim: unit).foregroundStyle(DSColor.textSecondary)
            }
        }
        .onAppear { text = Self.format(value, locale: locale) }
        // A value that is not what was typed came from elsewhere ("Suggest macros") and is shown at once. Not in a field just
        // emptied for a new number: where 1 g is the least, a "1" appeared there and 150 became 1150.
        .onChange(of: value) { _, new in if !focused || (new != typed && !text.isEmpty) { text = Self.format(new, locale: locale) } }
        // Leaving the field shows what is kept: 99999 where 5000 is the most becomes 5000.
        .onChange(of: focused) { _, now in if !now { text = Self.format(value, locale: locale) } }
        .frame(minHeight: HitTarget.minimum)
        // The whole row starts typing, not only the few points of the number.
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }

    private var typed: Double { min(max(Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0, 0), maximum) }

    static func format(_ value: Double, locale: Locale) -> String {
        value == 0 ? "" : value.formatted(.number.precision(.fractionLength(0...1)).grouping(.never).locale(locale))
    }
}

/// "P 20 · C 30 · F 10" with the short macro names of the app language (TR: P / K / Y).
struct MacroLine: View {
    let protein: Double
    let carbs: Double
    let fat: Double
    /// How much was eaten, in front of what is in it.
    var grams: Double?
    @Environment(\.locale) private var locale

    var body: some View {
        // Digits must never be dropped: when the line is too narrow for the text size, the three stand under each other.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.xs) {
                if let amount {
                    Text(verbatim: amount)
                    Text(verbatim: "·")
                }
                pair("nutrition.macro.short.protein", protein)
                Text(verbatim: "·")
                pair("nutrition.macro.short.carbs", carbs)
                Text(verbatim: "·")
                pair("nutrition.macro.short.fat", fat)
            }
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                if let amount { Text(verbatim: amount) }
                pair("nutrition.macro.short.protein", protein)
                pair("nutrition.macro.short.carbs", carbs)
                pair("nutrition.macro.short.fat", fat)
            }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
    }

    private var amount: String? { grams.flatMap { $0 >= 1 ? "\(Int($0.rounded())) g" : nil } }

    private var spoken: String {
        let macros = [("nutrition.macro.protein", protein), ("nutrition.macro.carbs", carbs), ("nutrition.macro.fat", fat)]
            .map { "\(LocalizedText.string($0.0, locale: locale)) \(Int($0.1.rounded())) g" }
        return ([amount].compactMap(\.self) + macros).joined(separator: ", ")
    }

    private func pair(_ key: LocalizedStringKey, _ grams: Double) -> some View {
        HStack(spacing: Spacing.xxs) {
            Text(key)
            Text(verbatim: "\(Int(grams.rounded()))")
        }
    }
}

/// What a food is made of: one bar with a piece for each macro, as long as its share of the energy, and the grams in equal columns below.
struct MacroSplit: View {
    let protein: Double
    let carbs: Double
    let fat: Double
    @Environment(\.locale) private var locale

    init(protein: Double, carbs: Double, fat: Double) {
        (self.protein, self.carbs, self.fat) = (protein, carbs, fat)
    }

    init(values: NutritionTargetValues) {
        self.init(protein: Double(values.proteinG), carbs: Double(values.carbsG), fat: Double(values.fatG))
    }

    private struct Macro {
        let title: LocalizedStringKey
        let grams: Double
        let energy: Double
        let tint: Color
    }

    private var macros: [Macro] {
        [
            Macro(title: "nutrition.macro.protein", grams: protein, energy: protein * 4, tint: DSColor.nutritionProtein),
            Macro(title: "nutrition.macro.carbs", grams: carbs, energy: carbs * 4, tint: DSColor.nutritionCarbs),
            Macro(title: "nutrition.macro.fat", grams: fat, energy: fat * 9, tint: DSColor.nutritionFat),
        ]
    }

    var body: some View {
        let macros = macros, total = max(macros.reduce(0) { $0 + $1.energy }, 1)
        VStack(alignment: .leading, spacing: Spacing.md) {
            MiniShares(macros.map { .init($0.energy, tint: $0.tint) })
            AdaptiveRow(spacing: Spacing.sm) {
                ForEach(macros, id: \.tint) { macro in column(macro, share: macro.energy / total) }
            }
        }
        .dsAnimation(DSMotion.move, value: [protein, carbs, fat])
    }

    private func column(_ macro: Macro, share: Double) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            HStack(spacing: Spacing.xs) {
                Circle().fill(macro.tint).frame(width: 8, height: 8).accessibilityHidden(true)
                Text(macro.title).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            FigureText(LocalizedText.string("nutrition.recipes.grams %lld", locale: locale, Int(macro.grams.rounded())))
                .contentTransition(.numericText(value: macro.grams))
            Text(verbatim: share.formatted(.percent.precision(.fractionLength(0)).locale(locale)))
                .font(DSFont.footnote)
                .foregroundStyle(DSColor.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
