import DataKit
import DesignSystem
import Foundation
import SwiftData
import SwiftUI

/// Opens the app's local store.
enum LocalStore {
    /// The app-group store, or the app's own sandbox when the build has no app group (unsigned builds).
    ///
    /// Any other failure (a migration that did not go through, a full disk, a device not unlocked since it started)
    /// returns nil. The data is still in the app group then, so opening an empty store elsewhere would show the user
    /// an empty account and collect new workouts in a place the app leaves again on the next launch.
    static func open(
        appGroupID: String?,
        production: (String) throws -> ModelContainer = { try DataStore.production(appGroupID: $0) },
        sandbox: () throws -> ModelContainer = { try DataStore.onDisk(directory: sandboxDirectory) }
    ) -> ModelContainer? {
        do {
            guard let appGroupID else {
                Log.app.error("AppGroupID missing from Info.plist; using the app sandbox for local data.")
                return try sandbox()
            }
            do {
                return try production(appGroupID)
            } catch is DataKit.DataStore.StoreError {
                Log.app.error("No app group in this build; using the app sandbox for local data.")
                return try sandbox()
            }
        } catch {
            Log.app.error("The local store could not be opened: \(error)")
            return nil
        }
    }

    /// Where the store lives without an app group: Application Support, not the root of the sandbox.
    private static var sandboxDirectory: URL {
        let base = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }
}

/// Shown instead of the app while its store cannot be opened.
struct StoreUnavailableView: View {
    let retry: @MainActor () -> Void

    var body: some View {
        VStack(spacing: Spacing.sm) {
            ErrorState(title: "store.unavailable.title", message: "store.unavailable.message", retry: retry)
            if let support = LegalLinks.current.support {
                Link(destination: support) {
                    Text("store.unavailable.support").font(DSFont.subheadline).foregroundStyle(DSColor.accent)
                        .frame(minHeight: HitTarget.minimum)
                }
                .accessibilityIdentifier("store-support")
            }
        }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DSColor.background.ignoresSafeArea())
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("store-unavailable")
    }
}
