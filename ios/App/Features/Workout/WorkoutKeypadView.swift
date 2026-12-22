import DesignSystem
import SwiftUI

/// The numeric keypad shown under the set list while a weight or reps field is being edited.
struct WorkoutKeypadView: View {
    let model: ActiveWorkoutModel
    let editing: ActiveWorkoutModel.Editing

    /// The main key finishes the set instead of moving on.
    private var completes: Bool { model.keypadCompletesSet }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.sm), count: 4)

    var body: some View {
        VStack(spacing: Spacing.sm) {
            header
            LazyVGrid(columns: columns, spacing: Spacing.sm) {
                ForEach([1, 2, 3], id: \.self) { digit($0) }
                stepKey(-1)
                ForEach([4, 5, 6], id: \.self) { digit($0) }
                stepKey(1)
                ForEach([7, 8, 9], id: \.self) { digit($0) }
                key("workout.keypad.same", id: "keypad-same") { model.pressSameAsPrevious() }
                if editing.keypad.allowsDecimal {
                    key(Text(verbatim: model.decimalSeparator), id: "keypad-decimal") { model.pressDecimal() }
                } else {
                    Color.clear.frame(height: HitTarget.button)
                }
                digit(0)
                iconKey("delete.left", label: "workout.keypad.delete", id: "keypad-delete") { model.pressBackspace() }
                Button {
                    Haptics.play(completes ? .success : .light)
                    Task { await model.advance() }
                } label: {
                    Image(systemName: editing.keypad.field == .weight ? "arrow.right" : "checkmark")
                        .font(DSFont.headline).contentTransition(.symbolEffect(.replace))
                        .frame(maxWidth: .infinity, minHeight: HitTarget.button)
                }
                .buttonStyle(KeypadKeyStyle(isPrimary: true))
                .disabled(!model.keypadIsValid)
                .accessibilityLabel(completes ? "workout.set.complete" : "workout.keypad.next")
                .accessibilityIdentifier("keypad-next")
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.top, Spacing.xs)
        .padding(.bottom, Spacing.sm)
        .background(DSColor.surface)
        .screenIdentifier("workout-keypad")
    }

    private var header: some View {
        HStack {
            Text(editing.keypad.field == .weight ? "workout.field.weight \(model.unit.symbol)" : "workout.field.reps")
                .font(DSFont.callout)
                .foregroundStyle(DSColor.textSecondary)
            Spacer()
            Text(verbatim: editing.keypad.displayText(decimalSeparator: model.decimalSeparator))
                .font(DSFont.numericLarge)
                .monospacedDigit()
                .accessibilityIdentifier("keypad-value")
            Button { Task { await model.dismissKeypad() } } label: {
                Image(systemName: "keyboard.chevron.compact.down").foregroundStyle(DSColor.textSecondary)
                    .frame(width: HitTarget.minimum, height: HitTarget.minimum).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("workout.keypad.close")
            .accessibilityIdentifier("keypad-close")
        }
    }

    private func digit(_ value: Int) -> some View {
        key(Text(verbatim: String(value)), id: "keypad-\(value)") { model.press(digit: value) }
    }

    private func stepKey(_ direction: Int) -> some View {
        let amount = editing.keypad.field == .weight ? model.plateStep : 1
        let number = WorkoutKeypad.format(amount, field: editing.keypad.field).replacingOccurrences(of: ".", with: model.decimalSeparator)
        return key(Text(verbatim: (direction > 0 ? "+" : "−") + number), id: direction > 0 ? "keypad-plus" : "keypad-minus") { model.pressStep(direction) }
    }

    private func key(_ title: LocalizedStringKey, id: String, action: @escaping () -> Void) -> some View {
        key(Text(title), id: id, action: action)
    }

    private func key(_ title: Text, id: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.play(.light)
            action()
        } label: {
            title.font(DSFont.numericMedium).lineLimit(1).minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, minHeight: HitTarget.button)
        }
        .buttonStyle(KeypadKeyStyle())
        .accessibilityIdentifier(id)
    }

    private func iconKey(_ systemName: String, label: LocalizedStringKey, id: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.play(.light)
            action()
        } label: {
            Image(systemName: systemName).frame(maxWidth: .infinity, minHeight: HitTarget.button)
        }
        .buttonStyle(KeypadKeyStyle())
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

/// A flat key that lights up while the finger is on it.
private struct KeypadKeyStyle: ButtonStyle {
    var isPrimary = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
        configuration.label
            .foregroundStyle(isPrimary ? DSColor.onAccent : DSColor.textPrimary)
            .background(isPrimary ? DSColor.accentFill : DSColor.surfaceOverlay, in: shape)
            .overlay(shape.fill(DSColor.textPrimary.opacity(configuration.isPressed ? 0.16 : 0)))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(shape)
    }
}
