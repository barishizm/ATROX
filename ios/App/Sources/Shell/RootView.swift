import DesignSystem
import GoogleSignIn
import SwiftUI

/// Picks the screen for the current session state.
struct RootView: View {
    @Environment(AppContainer.self) private var container
    @State private var handledEpoch = 0
    @State private var gate = LaunchGate()

    var body: some View {
        let root = container.root
        Group {
            switch root.state {
            case .loading: DSColor.background.ignoresSafeArea()
            case .signedOut: AuthFlowView(model: container.authFlow)
            case .needsOnboarding: OnboardingFlowView()
            case .ready:
                MainTabView().overlay {
                    if let sync = container.sync, container.hasServerAccount {
                        if root.isNewAccount { NewAccountOverlay(sync: sync) } else { RestoreOverlay(sync: sync) }
                    }
                }
            }
        }
        .id(root.epoch)
        .dsAnimation(DSMotion.move, value: root.state)
        .environment(gate)
        // Here and not on the tabs: it also draws the clock in white on the photographs before them.
        .background(CelebrationWindowInstaller(container: container))
        .overlay { LaunchCurtain(hasRoot: root.state != .loading, waitsForPage: root.state == .ready, gate: gate) }
        .task { await root.start() }
        #if DEBUG
        .task { await DebugScreens.openSignedOut(container) }
        #endif
        // Sync follows the session (P045): sign-in starts it (with the first restore).
        .task(id: SessionKey(state: root.state, epoch: root.epoch)) {
            // A session that was swapped for another account in one step never showed `.signedOut`: end it here.
            if root.epoch != handledEpoch {
                handledEpoch = root.epoch
                await container.sessionEndedExternally()
            }
            await container.sessionChanged(root.state)
        }
        .task { await container.passwordRecovery.listen() }
        .fullScreenCover(
            isPresented: Binding(
                get: { container.passwordRecovery.isPresented },
                set: { shown in if !shown, container.passwordRecovery.isPresented { Task { await container.passwordRecovery.cancel() } } }
            )
        ) {
            NewPasswordView(model: container.passwordRecovery)
        }
        .alert("auth.link.failed.title", isPresented: Bindable(container.passwordRecovery).linkFailed) {
            Button("common.close", role: .cancel) {}
        } message: {
            Text("auth.link.failed.message")
        }
        .onOpenURL { url in
            // Google returns through its reversed-client-ID scheme; everything else is a Supabase auth link
            // (email confirmation, password reset) on the app's deep-link scheme.
            if GIDSignIn.sharedInstance.handle(url) { return }
            // "Copy to ATROX" from the share sheet of another app; opens once the main shell is up.
            if url.isFileURL { return container.importRequest = ImportRequest(file: url) }
            // Navigation links (friend invites, tabs) wait in the router until the main shell is up.
            if container.deepLinks.receive(url: url) { return }
            Task {
                if let result = await container.authService?.handle(url: url) { container.passwordRecovery.linkOpened(result) }
                await container.resolveGuestLink()
            }
        }
    }
}

private struct SessionKey: Hashable {
    let state: SessionState
    let epoch: Int
}
