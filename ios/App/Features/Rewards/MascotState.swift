import DesignSystem
import SwiftUI

/// An empty page with the mascot in it: what will stand here, and the one thing to do about it. `EmptyState` with its plain
/// symbol stays for errors and for things that do not exist.
struct MascotState<Action: View>: View {
    let pose: MascotPose
    let title: LocalizedStringKey
    var message: LocalizedStringKey?
    @ViewBuilder let action: () -> Action

    var body: some View {
        VStack(spacing: Spacing.md) {
            MascotView(pose: pose, size: 132, popsIn: true)
                .background { StageLight().frame(width: 280, height: 220) }
                .accessibilityHidden(true)
            VStack(spacing: Spacing.xs) {
                Text(title).font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                if let message { Text(message).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary) }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            action().frame(maxWidth: 300)
        }
        .frame(maxWidth: 420)
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.xl)
        .frame(maxWidth: .infinity)
    }
}

extension MascotState where Action == EmptyView {
    init(pose: MascotPose, title: LocalizedStringKey, message: LocalizedStringKey? = nil) {
        self.init(pose: pose, title: title, message: message) { EmptyView() }
    }
}

extension MascotState where Action == PrimaryButton {
    init(
        pose: MascotPose, title: LocalizedStringKey, message: LocalizedStringKey? = nil, actionTitle: LocalizedStringKey,
        perform: @escaping @MainActor () -> Void
    ) {
        self.init(pose: pose, title: title, message: message) { PrimaryButton(actionTitle, action: perform) }
    }
}
