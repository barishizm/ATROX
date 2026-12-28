import DesignSystem
import SwiftUI
import UIKit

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
        .task { await Self.selectNumbersOnFocus() }
    }

    /// A number that is already there is selected when its field opens, so typing replaces it: today's weight after "61" read
    /// "616". Another tap places the cursor as usual. Names keep the cursor at their end.
    private static func selectNumbersOnFocus() async {
        for await note in NotificationCenter.default.notifications(named: UITextField.textDidBeginEditingNotification) {
            guard let field = note.object as? UITextField, [.decimalPad, .numberPad].contains(field.keyboardType) else { continue }
            field.selectedTextRange = field.textRange(from: field.beginningOfDocument, to: field.endOfDocument)
        }
    }

    /// For a field that may stand on a page without steps.
    @ViewBuilder
    func focused(_ focus: FocusState<String?>.Binding?, id: String) -> some View {
        if let focus { focused(focus, equals: id) } else { self }
    }
}
