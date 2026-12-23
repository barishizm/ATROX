import DesignSystem
import SwiftUI

/// The paywall over the feature that asked for it. Closing it, or subscribing, returns to exactly that place.
struct PaywallSheet: View {
    /// nil when Pro is offered without a locked feature behind it (after the first score).
    let feature: ProFeature?
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PaywallView(feature: feature)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("common.close") { dismiss() }.fontWeight(.semibold).tint(.white).foregroundStyle(.white).accessibilityIdentifier("paywall-close")
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
        }
        .onChange(of: container.purchases.isPro) { _, isPro in if isPro { dismiss() } }
    }
}
