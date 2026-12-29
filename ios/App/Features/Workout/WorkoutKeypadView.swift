import DesignSystem
import SwiftUI

/// The numeric keypad shown under the set list while a weight or reps field is being edited.
struct WorkoutKeypadView: View {
    let model: ActiveWorkoutModel
    let editing: ActiveWorkoutModel.Editing
    @AppStorage(WorkoutPreferences.showRirKey) private var showsRir = true

    /// The main key finishes the set instead of moving on.
    private var completes: Bool { model.keypadCompletesSet }

    var body: some View {
        VStack(spacing: Spacing.sm) {
            header
            if showsRir, editing.keypad.field != .weight {
                RirPicker(value: Binding(get: { editing.rir }, set: { model.slideRir($0) }), isCompact: true) {
                    Task { await model.saveRir() }
                }
                .accessibilityIdentifier("keypad-rir")
                .dsTransition(.opacity)
            }
            // Not a lazy grid: its cells do not take part in the panel's movement and appear in place at once.
            Grid(horizontalSpacing: Spacing.sm, verticalSpacing: Spacing.sm) {
                GridRow {
                    ForEach([1, 2, 3], id: \.self) { digit($0) }
                    stepKey(-1)
                }
                GridRow {
                    ForEach([4, 5, 6], id: \.self) { digit($0) }
                    stepKey(1)
                }
                GridRow {
                    ForEach([7, 8, 9], id: \.self) { digit($0) }
                    key("workout.keypad.same", id: "keypad-same") { model.pressSameAsPrevious() }
                }
                GridRow {
                    if editing.keypad.allowsDecimal {
                        key(Text(verbatim: model.decimalSeparator), id: "keypad-decimal") { model.pressDecimal() }
                    } else {
                        Color.clear.frame(height: HitTarget.button)
                    }
                    digit(0)
                    iconKey("delete.left", label: "workout.keypad.delete", id: "keypad-delete") { model.pressBackspace() }
                    mainKey
                }
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.top, Spacing.sm)
        .padding(.bottom, Spacing.sm)
        .dockPanel()
        .geometryGroup()
        .onAppear { Haptics.prepare(.selection) }
        .screenIdentifier("workout-keypad")
    }

    /// Weight → reps → done.
    private var mainKey: some View {
        Button {
            if completes { Haptics.play(HapticMoment.setDone) } else { Haptics.play(.selection) }
            Task { await model.advance() }
        } label: {
            Image(systemName: editing.keypad.field == .weight ? "arrow.right" : "checkmark")
                .font(DSFont.headline).contentTransition(.symbolEffect(.replace))
                .frame(maxWidth: .infinity, minHeight: HitTarget.button)
        }
        .buttonStyle(KeypadKeyStyle(isPrimary: true))
        // On its way out the keypad has nothing to check any more; it leaves as it was.
        .disabled(model.editing != nil && !model.keypadIsValid)
        .accessibilityLabel(completes ? "workout.set.complete" : "workout.keypad.next")
        .accessibilityIdentifier("keypad-next")
    }

    private var header: some View {
        HStack(spacing: Spacing.sm) {
            Text(fieldName)
                .font(DSFont.subheadline)
                .minimumScaleFactor(0.6)
                .foregroundStyle(DSColor.textSecondary)
            if model.rest.isRunning {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "timer").font(DSFont.subheadline).foregroundStyle(DSColor.accent).accessibilityHidden(true)
                    RestClock(timer: model.rest, hero: nil, counts: true)
                }
                .padding(.leading, Spacing.sm)
                .dsTransition(.opacity)
            }
            Spacer(minLength: 0)
            Text(verbatim: editing.keypad.displayText(decimalSeparator: model.decimalSeparator))
                .dsHero(.number)
                .monospacedDigit()
                .fixedSize()
                .accessibilityIdentifier("keypad-value")
            Button { Task { await model.dismissKeypad() } } label: {
                Image(systemName: "keyboard.chevron.compact.down").foregroundStyle(DSColor.textSecondary)
                    .frame(width: HitTarget.minimum, height: HitTarget.minimum).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("workout.keypad.close")
            .accessibilityIdentifier("keypad-close")
        }
        .lineLimit(1)
        // Name, rest clock and value share one line; the value starts at 40 points and must stay whole.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var fieldName: LocalizedStringKey {
        switch editing.keypad.field {
        case .weight: "workout.field.weight \(model.unit.symbol)"
        case .reps: "workout.field.reps"
        case .seconds: "workout.field.seconds"
        }
    }

    private func digit(_ value: Int) -> some View {
        key(Text(verbatim: String(value)), id: "keypad-\(value)") { model.press(digit: value) }
    }

    private func stepKey(_ direction: Int) -> some View {
        let amount = model.keypadStep
        let number = WorkoutKeypad.format(amount, field: editing.keypad.field).replacingOccurrences(of: ".", with: model.decimalSeparator)
        return key(Text(verbatim: (direction > 0 ? "+" : "−") + number), id: direction > 0 ? "keypad-plus" : "keypad-minus") { model.pressStep(direction) }
    }

    private func key(_ title: LocalizedStringKey, id: String, action: @escaping () -> Void) -> some View {
        key(Text(title), id: id, action: action)
    }

    private func key(_ title: Text, id: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.play(.selection)
            action()
        } label: {
            title.font(DSFont.numericMedium).lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, Spacing.xxs)
                .frame(maxWidth: .infinity, minHeight: HitTarget.button)
        }
        .buttonStyle(KeypadKeyStyle())
        .accessibilityIdentifier(id)
    }

    private func iconKey(_ systemName: String, label: LocalizedStringKey, id: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.play(.selection)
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
        let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
        configuration.label
            .foregroundStyle(isPrimary ? DSColor.onAccent : DSColor.textPrimary)
            .background {
                shape.fill(isPrimary ? DSColor.accentFill : DSColor.surfaceOverlay)
            }
            .overlay(shape.fill(DSColor.textPrimary.opacity(configuration.isPressed ? 0.16 : 0)))
            .opacity(isEnabled ? 1 : 0.4)
            .contentShape(shape)
    }
}
