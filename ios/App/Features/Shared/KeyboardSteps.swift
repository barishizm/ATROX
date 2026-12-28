import DesignSystem
import SwiftUI

extension View {
    /// Up, down and away, over the keyboard of a form with number fields: a number pad has no return key.
    /// It takes its own room: the system's keyboard bar floats, and stood on the very row being typed in.
    /// - Parameter fields: in the order they stand on the page.
    func keyboardSteps(_ fields: [String], focus: FocusState<String?>.Binding) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            if let current = focus.wrappedValue, let index = fields.firstIndex(of: current) {
                HStack(spacing: Spacing.sm) {
                    Button { focus.wrappedValue = fields[index - 1] } label: { Image(systemName: "chevron.up") }
                        .disabled(index == 0)
                        .accessibilityLabel("keyboard.previous")
                        .accessibilityIdentifier("keyboard-previous")
                    Button { focus.wrappedValue = fields[index + 1] } label: { Image(systemName: "chevron.down") }
                        .disabled(index == fields.count - 1)
                        .accessibilityLabel("workout.keypad.next")
                        .accessibilityIdentifier("keyboard-next")
                    Spacer()
                    Button { focus.wrappedValue = nil } label: { Image(systemName: "keyboard.chevron.compact.down") }
                        .accessibilityLabel("keyboard.hide")
                        .accessibilityIdentifier("keyboard-hide")
                }
                .buttonStyle(.dsGlass(.clear, size: .icon))
                .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm)
                .background(DSColor.background)
            }
        }
    }

    /// For a field that may stand on a page without steps.
    @ViewBuilder
    func focused(_ focus: FocusState<String?>.Binding?, id: String) -> some View {
        if let focus { focused(focus, equals: id) } else { self }
    }
}
