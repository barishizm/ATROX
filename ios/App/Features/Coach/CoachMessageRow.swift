import CoachKit
import DesignSystem
import SwiftUI

/// One bubble: the user's message on the right, the coach's answer (Markdown, copy, proposal cards) on the left.
struct CoachMessageRow: View {
    let message: CoachMessage
    let model: CoachModel
    let activityKey: String?
    @Environment(\.locale) private var locale

    var body: some View {
        switch message.role {
        case .user: userBubble
        case .assistant: assistant
        }
    }

    private var userBubble: some View {
        VStack(alignment: .trailing, spacing: Spacing.xs) {
            if let attachment = message.attachment { attachmentView(attachment) }
            Text(verbatim: message.text)
                .font(DSFont.body).foregroundStyle(DSColor.onAccent)
                .padding(.horizontal, Spacing.md).padding(.vertical, 10)
                .background(DSColor.accentFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.leading, Spacing.xl * 1.5)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coach-user-message")
    }

    /// The photo the user sent (its thumbnail, on the device that sent it) or the file's name.
    @ViewBuilder
    private func attachmentView(_ attachment: CoachMessage.Attachment) -> some View {
        if attachment.kind == .photo, let data = attachment.thumbnail, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFill()
                .frame(width: 148, height: 148)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .accessibilityLabel(Text("coach.attach.photo.sent"))
        } else {
            Label {
                if let name = attachment.name {
                    Text(verbatim: name).lineLimit(1).truncationMode(.middle)
                } else {
                    Text("coach.attach.photo.sent")
                }
            } icon: {
                Image(systemName: attachment.kind == .photo ? "photo" : "doc.text").foregroundStyle(DSColor.accent)
            }
            .font(DSFont.callout).foregroundStyle(DSColor.textPrimary)
            .padding(.horizontal, Spacing.md).padding(.vertical, 10)
            .background(DSColor.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    /// The coach writes straight onto the page, like an answer, not a chat bubble.
    private var assistant: some View { assistantContent }

    private var assistantContent: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if message.status == .streaming && message.text.isEmpty {
                activity
            } else if !message.text.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    MarkdownTextView(text: message.text)
                        .foregroundStyle(DSColor.textPrimary)
                        .textSelection(.enabled)
                    if message.status == .partial { partialNote }
                    if message.status == .complete { copyButton }
                }
                .accessibilityIdentifier("coach-answer")
            }
            ForEach(message.proposals) { proposal in
                ProposalCardView(proposal: proposal, model: model)
            }
            if message.status == .streaming && !message.text.isEmpty, let activityKey { activityLine(activityKey) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var activity: some View {
        if let activityKey {
            activityLine(activityKey)
        } else {
            TypingIndicator().accessibilityIdentifier("coach-typing")
        }
    }

    private func activityLine(_ key: String) -> some View {
        HStack(spacing: Spacing.sm) {
            ProgressView().controlSize(.small)
            Text(verbatim: Self.activityText(key, locale: locale)).font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("coach-activity")
    }

    private var partialNote: some View {
        Label("coach.message.partial", systemImage: "scissors")
            .font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
    }

    private var copyButton: some View {
        Button {
            UIPasteboard.general.string = message.text
        } label: {
            Label("coach.message.copy", systemImage: "doc.on.doc").font(DSFont.footnote)
        }
        .foregroundStyle(DSColor.textTertiary)
        .frame(minHeight: HitTarget.minimum, alignment: .leading)
        .accessibilityIdentifier("coach-copy")
    }

    /// "Looking at your workout history…" for `coach.tool.<name>`; unknown tools get a generic line.
    static func activityText(_ key: String, locale: Locale) -> String {
        let text = LocalizedText.string(key, locale: locale, arguments: [])
        return text == key ? LocalizedText.string("coach.tool.generic", locale: locale, arguments: []) : text
    }
}

/// Three pulsing dots while the coach has not written anything yet.
struct TypingIndicator: View {
    @State private var phase = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(0..<3, id: \.self) { index in
                Circle().fill(DSColor.textTertiary).frame(width: 8, height: 8)
                    .opacity(reduceMotion || phase ? 1 : 0.3)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.6).repeatForever().delay(Double(index) * 0.2), value: phase)
            }
        }
        .padding(.vertical, Spacing.sm)
        .onAppear { phase = true }
        .accessibilityLabel(Text("coach.typing"))
    }
}
