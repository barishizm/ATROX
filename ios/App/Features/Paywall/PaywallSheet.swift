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
                    // The glass is dark over the photograph and light once a light page has scrolled up behind it (`barsOnPhoto`).
                    DSToolbarItem(placement: .cancellationAction) {
                        Button("common.close") { dismiss() }.accessibilityIdentifier("paywall-close")
                    }
                }
        }
        .onChange(of: container.purchases.isPro) { _, isPro in if isPro { dismiss() } }
    }
}
