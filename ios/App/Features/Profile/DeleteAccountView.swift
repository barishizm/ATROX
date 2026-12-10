import DesignSystem
import StoreKit
import SwiftUI

/// Two-step account deletion: an explanation, then typing the confirmation word.
struct DeleteAccountView: View {
    @Bindable var account: AccountModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var fieldFocused: Bool
    @State private var showsSubscriptions = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.lg) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(DSColor.error)
                    .frame(width: 64, height: 64)
                    .background(DSColor.error.opacity(0.16), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .accessibilityHidden(true)
                if account.deletionStep == .confirm { confirmStep } else { explainStep }
            }
            .padding(Spacing.lg)
            .frame(maxWidth: 520, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .workoutScreen(glow: false)
        .navigationTitle("account.delete.title")
        .navigationBarTitleDisplayMode(.inline)
        .task { if account.deletionStep == nil { account.beginDeletion() } }
        .onDisappear { account.cancelDeletion() }
        .animation(.snappy, value: account.deletionStep)
        .manageSubscriptionsSheet(isPresented: $showsSubscriptions)
        .accessibilityIdentifier("delete-account-screen")
    }

    private var explainStep: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("account.delete.explain.title").font(DSFont.title).foregroundStyle(DSColor.textPrimary)
            Text("account.delete.explain.body").font(DSFont.body).foregroundStyle(DSColor.textSecondary)
            VStack(alignment: .leading, spacing: Spacing.sm) {
                Text("account.delete.subscription").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
                Button("account.delete.manageSubscription") { showsSubscriptions = true }
                    .font(DSFont.callout)
                    .frame(minHeight: HitTarget.minimum)
                    .accessibilityIdentifier("delete-manage-subscription")
            }
            WorkoutActionButton("account.delete.continue") { account.continueToConfirmation() }
                .accessibilityIdentifier("delete-continue")
            WorkoutQuietButton(title: "common.cancel") { dismiss() }
        }
    }

    private var confirmStep: some View {
        VStack(alignment: .leading, spacing: Spacing.md) {
            Text("account.delete.confirm.title").font(DSFont.title).foregroundStyle(DSColor.textPrimary)
            Text("account.delete.confirm.prompt \(account.confirmationWord)")
                .font(DSFont.body)
                .foregroundStyle(DSColor.textSecondary)
            TextField("", text: $account.confirmationText)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .focused($fieldFocused)
                .padding(.horizontal, Spacing.md)
                .frame(minHeight: HitTarget.button)
                .glassEffect(Glass.regular.tint(dsGlassDim), in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                .accessibilityLabel(Text("account.delete.confirm.field"))
                .accessibilityIdentifier("delete-confirm-field")
            if account.deleteFailed {
                Text("account.delete.failed").font(DSFont.footnote).foregroundStyle(DSColor.error)
            }
            Button(role: .destructive) {
                Task { await account.confirmDeletion() }
            } label: {
                HStack {
                    if account.isDeleting { ProgressView() }
                    Text("account.delete.final")
                }
                .font(DSFont.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: HitTarget.button)
                .background(DSColor.error.opacity(account.canDelete ? 1 : 0.35), in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(PressScaleStyle())
            .disabled(!account.canDelete)
            .accessibilityIdentifier("delete-final")
            WorkoutQuietButton(title: "common.cancel") { dismiss() }
        }
        .task { fieldFocused = true }
    }
}
