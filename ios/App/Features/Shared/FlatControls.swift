import DesignSystem
import SwiftUI

/// A search field that sits under the title and stays there. The system one floats over the list as glass, so rows show
/// through what is being typed.
struct FlatSearchField: View {
    let prompt: LocalizedStringKey
    @Binding var text: String
    let identifier: String
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "magnifyingglass").foregroundStyle(DSColor.textSecondary).accessibilityHidden(true)
            TextField(prompt, text: $text)
                .font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($isFocused)
                .accessibilityIdentifier(identifier)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(DSColor.textTertiary)
                        .frame(width: HitTarget.minimum, height: HitTarget.minimum).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("search.clear")
            }
        }
        .padding(.leading, Spacing.md)
        .padding(.trailing, text.isEmpty ? Spacing.md : 0)
        .frame(minHeight: HitTarget.minimum)
        .background(DSColor.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
    }
}

extension View {
    /// A sheet that covers part of the screen, on the app's own surface instead of the system's glass.
    func flatSheet(_ detents: Set<PresentationDetent>) -> some View {
        presentationDetents(detents).presentationBackground(DSColor.surface)
    }
}
