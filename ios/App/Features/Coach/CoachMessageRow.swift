import CoachKit
import DesignSystem
import SwiftUI

/// One bubble: the user's message on the right, the coach's answer (Markdown, copy / read aloud, proposal cards)
/// on the left.
struct CoachMessageRow: View {
    let message: CoachMessage
    let model: CoachModel
    let activityKey: String?
    let reader: SpeechReader
    @Environment(\.locale) private var locale
    @State private var copied = false
    /// Previews read from this device's photo store for a message that came back from the server.
    @State private var stored: [Data] = []

    var body: some View {
        switch message.role {
        case .user: userBubble
        case .assistant: assistant
        }
    }

    private var userBubble: some View {
        VStack(alignment: .trailing, spacing: Spacing.xs) {
            if !photoSlots.isEmpty { photoGrid }
            ForEach(Array(files.enumerated()), id: \.offset) { _, file in fileChip(file) }
            Text(verbatim: message.text)
                .font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                .padding(.horizontal, Spacing.md).padding(.vertical, 10)
                .background(DSColor.surfaceOverlay, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.leading, Spacing.xl * 1.5)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coach-user-message")
        .task(id: message.id) {
            // Always read the previews kept on this device: the same message may be swapped for the server's copy
            // (same id, marker only) after this appears, and the task would not run again.
            guard !photoSlots.isEmpty else { return }
            stored = await model.photos(for: message.id)
        }
    }

    private var photoSlots: [CoachMessage.Attachment] { message.attachments.filter { $0.kind == .photo } }
    private var files: [CoachMessage.Attachment] { message.attachments.filter { $0.kind == .file } }

    private func photoData(_ index: Int) -> Data? {
        photoSlots[index].thumbnail ?? (stored.indices.contains(index) ? stored[index] : nil)
    }

    /// One photo large; two side by side; three or four in a two-column grid.
    private var photoGrid: some View {
        let count = photoSlots.count
        let side: CGFloat = count == 1 ? 180 : 112
        let columns = Array(repeating: GridItem(.fixed(side), spacing: Spacing.xs), count: min(count, 2))
        return LazyVGrid(columns: columns, alignment: .trailing, spacing: Spacing.xs) {
            ForEach(0..<count, id: \.self) { index in
                Group {
                    if let data = photoData(index), let image = UIImage(data: data) {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        ZStack {
                            DSColor.surface
                            Image(systemName: "photo").font(DSFont.icon(.large, weight: .regular)).foregroundStyle(DSColor.textTertiary)
                        }
                    }
                }
                .frame(width: side, height: side)
                .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
                .accessibilityLabel(Text("coach.attach.photo.sent"))
            }
        }
        .fixedSize()
        .screenIdentifier("coach-message-photos")
    }

    private func fileChip(_ file: CoachMessage.Attachment) -> some View {
        Label {
            Text(verbatim: file.name ?? "").lineLimit(1).truncationMode(.middle)
        } icon: {
            Image(systemName: "doc.text").foregroundStyle(DSColor.accent)
        }
        .font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
        .padding(.horizontal, Spacing.md).padding(.vertical, 10)
        .dsSurface(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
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
                    if message.status == .complete { actions }
                }
                .screenIdentifier("coach-answer")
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
            Text(verbatim: Self.activityText(key, locale: locale)).font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("coach-activity")
    }

    private var partialNote: some View {
        Label("coach.message.partial", systemImage: "scissors")
            .font(DSFont.footnote).foregroundStyle(DSColor.textTertiary)
    }

    /// Copy and read aloud: icons only, in the quiet tone of the text around them.
    private var actions: some View {
        // The 44pt touch areas overlap a little so the glyphs sit close together.
        HStack(spacing: -12) {
            actionButton(
                copied ? "checkmark" : "doc.on.doc",
                label: copied ? "coach.message.copied" : "coach.message.copy",
                id: "coach-copy"
            ) {
                UIPasteboard.general.string = message.text
                copied = true
                Task {
                    try? await Task.sleep(for: .seconds(1.5))
                    copied = false
                }
            }
            actionButton(
                reader.isSpeaking(message.id) ? "stop.circle" : "speaker.wave.2",
                label: reader.isSpeaking(message.id) ? "coach.message.stopReading" : "coach.message.readAloud",
                id: "coach-read-aloud",
                active: reader.isSpeaking(message.id)
            ) {
                reader.toggle(id: message.id, text: message.text, locale: locale)
            }
        }
        // Lines the first icon up with the text above it.
        .padding(.leading, -Self.iconInset)
    }

    private func actionButton(
        _ symbol: String, label: LocalizedStringKey, id: String, active: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(DSFont.icon(.small, weight: .regular))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: HitTarget.minimum, height: HitTarget.minimum)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(active ? DSColor.textPrimary : DSColor.textTertiary)
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    /// Half the gap between a 44pt target and its glyph.
    private static let iconInset: CGFloat = 15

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
                    .animation(reduceMotion ? nil : DSMotion.loop(0.6).delay(Double(index) * 0.2), value: phase)
            }
        }
        .padding(.vertical, Spacing.sm)
        .onAppear { phase = true }
        .accessibilityElement()
        .accessibilityLabel(Text("coach.typing"))
    }
}
