import DesignSystem
import SwiftData
import SwiftUI
import UserNotifications

@main
struct ATROXApp: App {
    @State private var container: AppContainer
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // The background tasks must find the container even when the system launches the app only for them,
        // before any view (and its `.task`) exists.
        let live = AppContainer.live()
        _container = State(initialValue: live)
        Self.attach(live)
        DiagnosticsCollector.shared.start()
        AppAnalytics.shared.appLaunched()
        BackgroundSync.shared.register()
        live.startHealthObservers()
        WeeklySummaryBackground.shared.register()
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
    }

    /// The background tasks work on the container the screens use.
    private static func attach(_ container: AppContainer) {
        BackgroundSync.shared.coordinator = container.sync
        WeeklySummaryBackground.shared.container = container
    }

    /// Tries the store again (the user freed up space, or the device has been unlocked since).
    private func reopenStore() {
        let live = AppContainer.live()
        guard !live.storeFailed else { return }
        container = live
        Self.attach(live)
        live.startHealthObservers()
    }

    var body: some Scene {
        WindowGroup {
            ContentView(reopenStore: reopenStore)
                .environment(container)
                .modifier(LocalStoreModifier(container: container.modelContainer))
                .task { await container.prepareCatalog() }
                .task {
                    NotificationRouter.shared.onWeeklySummary = { container.deepLinks.receive(.weeklySummary) }
                    await container.rescheduleWeeklySummary()
                }
                .task { await container.checkModelUpdate() }
                .task(id: container.root.state) {
                    await container.sendContributionIfDue()
                }
                // Midnight with the app open.
                .task {
                    for await _ in NotificationCenter.default.notifications(named: .NSCalendarDayChanged).map({ _ in () }) { container.noteDay() }
                }
                .id(ObjectIdentifier(container))
        }
        .onChange(of: scenePhase) { _, phase in
            // Here and not on the workout screen: a rest also runs out while the workout is minimised.
            Task { await container.restTimer.scenePhaseChanged(active: phase == .active) }
            // Sync triggers (P045): coming to the foreground syncs and starts the 15-minute timer; leaving stops it.
            switch phase {
            case .active:
                if container.storeFailed { reopenStore() }
                container.noteDay()
                container.cameToFront += 1
                container.sync?.appBecameActive()
                Task { await container.checkModelUpdate() }
                Task { await container.rescheduleWeeklySummary() }
                Task {
                    await container.purchases.refresh()
                    // Cancelled in the App Store meanwhile: there is nothing left to be reminded of.
                    let pro = container.purchases.entitlements
                    if !pro.isTrial || !pro.willRenew { await TrialReminder.cancel() }
                }
                container.openPendingIntentLink()
                Task { await container.refreshWidgets() }
                Task { await container.importFromHealth() }
            case .background:
                container.sync?.appEnteredBackground()
                BackgroundSync.shared.schedule()
            default: break
            }
        }
    }
}

/// Injects the SwiftData container into the view tree when one exists.
private struct LocalStoreModifier: ViewModifier {
    let container: ModelContainer?

    func body(content: Content) -> some View {
        if let container { content.modelContainer(container) } else { content }
    }
}
