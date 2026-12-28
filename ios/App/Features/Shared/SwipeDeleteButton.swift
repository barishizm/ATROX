import DesignSystem
import SwiftUI

/// The delete behind a swiped row. The app's white tint reaches into swipe actions and beats the red of the destructive
/// role: the bin stood white on white.
struct SwipeDeleteButton: View {
    let title: LocalizedStringKey
    let action: () -> Void

    init(_ title: LocalizedStringKey, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(role: .destructive, action: action) { Label(title, systemImage: "trash") }
            .tint(DSColor.swipeDelete)
    }
}
