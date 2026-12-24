import SwiftUI

extension View {
    /// A quiet label over a value or a group.
    public func dsLabel() -> some View {
        font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
    }
}
