import SwiftUI

extension View {
    /// Names a whole screen for UI tests. A plain `accessibilityIdentifier` on a page is inherited by the controls in
    /// its header and pinned footer and replaces their own names, so the page becomes a container of its own first.
    func screenIdentifier(_ id: String) -> some View {
        accessibilityElement(children: .contain).accessibilityIdentifier(id)
    }
}
