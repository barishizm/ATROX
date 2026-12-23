import DataKit
import SwiftUI

extension View {
    /// Stops a field at `limit` characters instead of refusing a long text afterwards, or without a word.
    func textLimit(_ limit: Int, _ text: Binding<String>) -> some View {
        onChange(of: text.wrappedValue) { _, new in
            let clipped = new.clipped(to: limit)
            if clipped != new { text.wrappedValue = clipped }
        }
    }
}
