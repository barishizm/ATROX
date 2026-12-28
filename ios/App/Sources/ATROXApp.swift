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
        live.warmCatalog()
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
                .progressViewStyle(.balls)
                .modifier(LocalStoreModifier(container: container.modelContainer))
                .task { await container.prepareCatalog() }
                .task {
                    NotificationRouter.shared.onOpen = { container.deepLinks.receive($0) }
                    await container.rescheduleWeeklySummary()
                }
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
                let isLaunch = container.cameToFront == 0
                container.cameToFront += 1
                container.sync?.appBecameActive()
                Task { await container.purchases.refresh() }
                container.openPendingIntentLink()
                Task { await container.saveWidgetWater() }
                Task {
                    // At launch the first page comes first: none of this is on it, and all of it works on the same data.
                    if isLaunch { try? await Task.sleep(for: .seconds(2)) }
                    async let model: Void = container.checkModelUpdate()
                    async let widgets: Void = container.refreshWidgets()
                    async let food: Void = container.refreshFoodWidget()
                    async let health: Void = container.importFromHealth()
                    await container.rescheduleWeeklySummary()
                    await container.rescheduleTrainingReminders()
                    _ = await (model, widgets, food, health)
                }
            case .background:
                container.sync?.appEnteredBackground()
                BackgroundSync.shared.schedule()
            default:
                // The plan may have been changed since the app was opened.
                Task { await container.rescheduleTrainingReminders() }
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
