import DesignSystem
import SwiftUI

/// What an empty conversation offers: first what stands out in the person's own training, then questions anyone could ask.
struct CoachStarters: View {
    let model: CoachModel
    let suggestions: [CoachSuggestion]
    /// Before one is sent: the keyboard and the microphone step aside.
    let onSend: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let shown = Array(suggestions.prefix(model.topic == nil ? 3 : 2))
        ProfileGroup {
            if let topic = model.topic {
                row(Text(verbatim: topic.title), note: Text("coach.topic.ask"), systemImage: topic.icon) { model.sendTopic() }
                ProfileDivider()
            }
            ForEach(shown) { suggestion in
                if suggestion != shown.first { ProfileDivider() }
                row(Text(suggestion.titleKey), note: Text(suggestion.subtitleKey), systemImage: suggestion.systemImage) {
                    model.sendSuggestion(suggestion)
                }
            }
        }
        .disabled(!model.canSendSuggestion)
    }

    private func row(_ title: Text, note: Text, systemImage: String, send: @escaping () -> Void) -> some View {
        Button {
            onSend()
            send()
        } label: {
            HStack(spacing: Spacing.md) {
                // The largest text needs the whole width for the words.
                if !typeSize.isAccessibilitySize { ProfileIcon(systemImage: systemImage) }
                VStack(alignment: .leading, spacing: Spacing.xxs) {
                    title.font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                    note.font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                }
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(DSFont.icon(.small))
                    .foregroundStyle(DSColor.textTertiary).accessibilityHidden(true)
            }
            .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm + 4)
            .frame(maxWidth: .infinity, minHeight: HitTarget.button, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressStyle())
        .accessibilityIdentifier("coach-suggestion")
    }
}
