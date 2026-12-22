import DesignSystem
import SwiftUI

/// The way in for someone who wants no account (yet). On every page a new person can end up on to register.
struct ContinueWithoutAccount: View {
    @Environment(AppContainer.self) private var container
    let isBusy: Bool

    var body: some View {
        if !container.isGuest {
            VStack(spacing: Spacing.xs) {
                Button { container.startGuest() } label: {
                    Text("guest.start").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: HitTarget.minimum).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
                .accessibilityIdentifier("welcome-guest")
                Text("guest.start.note").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// Creating an account (or signing in) from inside the app, for someone who has been using it without one.
struct AccountSheet: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        AuthFlowView(model: container.authFlow, onCancel: { dismiss() })
            .modifier(GuestLinkDialogs(isActive: true))
            .onAppear { container.isAccountSheetOpen = true }
            .onDisappear {
                container.isAccountSheetOpen = false
                if container.isGuest { container.authFlow.reset() }
            }
            .interactiveDismissDisabled(container.authFlow.isBusy)
            .preferredColorScheme(container.appearance.preference.colorScheme)
    }
}

/// The question an account with training of its own raises, and the note when a hand-over did not work.
struct GuestLinkDialogs: ViewModifier {
    @Environment(AppContainer.self) private var container
    /// The sheet asks while it is open, the main screen otherwise.
    let isActive: Bool

    func body(content: Content) -> some View {
        content
            .alert(
                "guest.link.title", isPresented: Binding(get: { isActive && container.guestQuestion != nil }, set: { _ in }),
                presenting: container.guestQuestion
            ) { _ in
                Button("guest.link.add") { Task { await container.answerGuestLink(.add) } }
                Button("guest.link.discard", role: .destructive) { Task { await container.answerGuestLink(.discard) } }
                Button("guest.link.notNow", role: .cancel) { Task { await container.answerGuestLink(.notNow) } }
            } message: { question in
                question.workouts > 0 ? Text("guest.link.message \(question.workouts)") : Text("guest.link.message.other")
            }
            .alert("workout.error.title", isPresented: Binding(
                get: { isActive && container.guestLinkFailed }, set: { if !$0 { container.guestLinkFailed = false } }
            )) {
                Button("workout.ok", role: .cancel) {}
            } message: {
                Text("guest.link.failed")
            }
            .alert("guest.link.done", isPresented: Binding(
                get: { isActive && container.guestLinkDone }, set: { if !$0 { container.guestLinkDone = false } }
            )) {
                Button("workout.ok", role: .cancel) {}
            } message: {
                Text("guest.link.done.message")
            }
            .alert("workout.error.title", isPresented: Binding(
                get: { isActive && container.guestEraseFailed }, set: { if !$0 { container.guestEraseFailed = false } }
            )) {
                Button("workout.ok", role: .cancel) {}
            } message: {
                Text("guest.erase.failed")
            }
    }
}

/// In place of a feature that runs on the server: what it is for and the way to an account.
struct AccountNeededView: View {
    let systemImage: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    @State private var showsSheet = false

    var body: some View {
        EmptyState(systemImage: systemImage, title: title, message: message, actionTitle: "guest.create") { showsSheet = true }
            .frame(maxHeight: .infinity)
            .sheet(isPresented: $showsSheet) { AccountSheet() }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("account-needed")
    }
}

/// Top of a guest's Profile: where their training is kept and how to keep it safe.
struct GuestAccountCard: View {
    @State private var showsSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("guest.card.title").font(DSFont.headline).foregroundStyle(DSColor.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("guest.card.body").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            WorkoutActionButton("guest.create") { showsSheet = true }
                .accessibilityIdentifier("guest-create-account")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.md)
        .dsChromeSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .sheet(isPresented: $showsSheet) { AccountSheet() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("guest-card")
    }
}
