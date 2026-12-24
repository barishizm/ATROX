import DataKit
import DesignSystem
import SwiftUI

/// Live nutrition preview for the admin editors: calories in large type, a protein/carbs/fat bar, and a hint with a
/// one-tap fix when the calories are far from what the macros add up to (4 kcal/g protein and carbs, 9 kcal/g fat).
struct AdminMacroPreview: View {
    let title: LocalizedStringKey
    let kcal: Double
    let protein: Double
    let carbs: Double
    let fat: Double
    /// Replaces the calories with the macro estimate.
    let onUseEstimate: (Double) -> Void

    private var estimate: Double { MacroEnergy.estimate(protein: protein, carbs: carbs, fat: fat) }
    private var isOff: Bool { MacroEnergy.isOff(kcal: kcal, protein: protein, carbs: carbs, fat: fat) }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).dsLabel()
                Spacer()
                Text("admin.preview.kcal \(Int(kcal.rounded()))")
                    .font(DSFont.numericLarge)
                    .foregroundStyle(DSColor.textPrimary)
                    .contentTransition(.numericText(value: kcal))
            }
            bar
            HStack(alignment: .top) {
                macro("admin.preview.protein", grams: protein, energy: 4 * protein, color: DSColor.accentFill)
                macro("admin.preview.carbs", grams: carbs, energy: 4 * carbs, color: DSColor.highlight)
                macro("admin.preview.fat", grams: fat, energy: 9 * fat, color: DSColor.textTertiary)
            }
            if isOff { mismatch }
        }
        .padding(Spacing.md)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .dsAnimation(DSMotion.move, value: isOff)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("admin-macro-preview")
    }

    private var bar: some View {
        let total = max(1, estimate)
        return GeometryReader { proxy in
            if estimate > 0 {
                HStack(spacing: 3) {
                    Capsule().fill(DSColor.accentFill).frame(width: max(4, proxy.size.width * 4 * protein / total - 2))
                    Capsule().fill(DSColor.highlightFill).frame(width: max(4, proxy.size.width * 4 * carbs / total - 2))
                    Capsule().fill(DSColor.textTertiary)
                }
            } else {
                Capsule().fill(DSColor.surfaceRaised)
            }
        }
        .frame(height: 8)
        .dsAnimation(DSMotion.move, value: estimate)
        .accessibilityHidden(true)
    }

    private func macro(_ title: LocalizedStringKey, grams: Double, energy: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            HStack(spacing: Spacing.xs) {
                Circle().fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
                Text(title).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            }
            Text("admin.preview.grams \(grams.formatted(.number.precision(.fractionLength(0...1))))")
                .font(DSFont.numericSmall)
                .foregroundStyle(DSColor.textPrimary)
            Text("admin.preview.share \(Int((energy / max(1, estimate) * 100).rounded()))")
                .font(DSFont.footnote)
                .foregroundStyle(DSColor.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var mismatch: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(DSColor.warning).accessibilityHidden(true)
            Text("admin.preview.mismatch \(Int(estimate.rounded()))")
                .font(DSFont.footnote)
                .foregroundStyle(DSColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Spacing.xs)
            Button("admin.preview.useEstimate") {
                Haptics.play(.selection)
                onUseEstimate(estimate.rounded())
            }
            .font(DSFont.footnote.weight(.semibold))
            .buttonStyle(.bordered).buttonBorderShape(.dsButton)
            .tint(DSColor.accent)
            .accessibilityIdentifier("admin-use-estimate")
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

/// The first thing that blocks saving, shown while editing instead of only after Save.
struct AdminIssueBanner: View {
    /// A key under `admin.error.invalid.`; nil shows "ready to save".
    let issue: String?

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: issue == nil ? "checkmark.seal.fill" : "info.circle.fill")
                .foregroundStyle(issue == nil ? DSColor.success : DSColor.warning)
                .contentTransition(.symbolEffect(.replace))
                .accessibilityHidden(true)
            Group {
                if let issue { Text(LocalizedStringKey("admin.error.invalid." + issue)) } else { Text("admin.ready") }
            }
            .font(DSFont.footnote)
            .foregroundStyle(DSColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .dsAnimation(DSMotion.move, value: issue)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("admin-issue")
    }
}

/// A labelled number with its unit and a +/- stepper, so values can be nudged without the keyboard.
struct AdminNumberRow: View {
    let title: LocalizedStringKey
    @Binding var value: Double
    var unit: LocalizedStringKey?
    var step: Double = 1
    var range: ClosedRange<Double> = 0...10_000

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Text(title).foregroundStyle(DSColor.textPrimary).layoutPriority(1)
            Spacer(minLength: Spacing.xs)
            nudge("minus", by: -step).disabled(value <= range.lowerBound)
            TextField("", value: $value, format: .number.precision(.fractionLength(0...1)))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(DSFont.numericSmall)
                .frame(minWidth: 44, maxWidth: 72)
            if let unit { Text(unit).font(DSFont.footnote).foregroundStyle(DSColor.textTertiary).frame(minWidth: 24, alignment: .leading) }
            nudge("plus", by: step).disabled(value >= range.upperBound)
        }
    }

    private func nudge(_ symbol: String, by delta: Double) -> some View {
        Button {
            Haptics.play(.selection)
            // Keeps one decimal (6.3 g + 1 is 7.3 g), as the field shows.
            value = min(range.upperBound, max(range.lowerBound, ((value + delta) * 10).rounded() / 10))
        } label: {
            Image(systemName: symbol)
                .font(DSFont.icon(.small, weight: .bold))
                .frame(width: 28, height: 28)
                .background(DSColor.surfaceRaised, in: Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(DSColor.textSecondary)
        .accessibilityLabel(Text(delta < 0 ? "admin.decrease" : "admin.increase"))
    }
}
