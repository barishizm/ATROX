import CoachKit
import DesignSystem
import PhotosUI
import SwiftUI

/// The conversation: messages, tool activity, cards, the floating composer, and the failure states.
///
/// The composer is Liquid Glass, like the tab bar under it: an attach button and one field whose trailing control
/// switches between dictation, send and stop. Usage figures live in Settings > AI Coach, not here.
struct CoachChatView: View {
    @Bindable var model: CoachModel
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @State private var showsThreads = false
    @State private var showsPaywall = false
    @State private var showsAttachOptions = false
    @State private var showsPhotos = false
    @State private var showsFiles = false
    @State private var showsCamera = false
    @State private var photoItem: PhotosPickerItem?
    @State private var capturedImage: UIImage?
    @State private var attachmentFailed = false
    @State private var dictationDenied = false
    @State private var dictation = SpeechDictation()
    /// The draft as it was when dictation started; what is spoken is added after it.
    @State private var dictationBase = ""
    @FocusState private var inputFocused: Bool

    private var session: CoachSession { model.session }

    var body: some View {
        VStack(spacing: 0) {
            if !model.isOnline { offlineBanner }
            messages
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomArea }
        // The keyboard is not part of the safe area for this fill, so nothing black shows behind it.
        .background(DSColor.background.ignoresSafeArea())
        .navigationTitle("shell.tabbar.coach")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar { toolbar }
        .sheet(isPresented: $showsThreads) {
            NavigationStack { CoachThreadsView(model: model) { showsThreads = false } }
        }
        .sheet(isPresented: $showsPaywall) { NavigationStack { PaywallView(feature: .coachUnlimited) } }
        .photosPicker(isPresented: $showsPhotos, selection: $photoItem, matching: .images)
        .fileImporter(isPresented: $showsFiles, allowedContentTypes: CoachAttachmentReader.fileTypes) { result in
            guard case .success(let url) = result else { return }
            Task { await attachFile(url) }
        }
        .fullScreenCover(isPresented: $showsCamera, onDismiss: cameraDismissed) {
            CameraPicker { image in
                capturedImage = image
                showsCamera = false
            }
            .ignoresSafeArea()
        }
        .alert("coach.attach.failed", isPresented: $attachmentFailed) {
            Button("coach.ok", role: .cancel) {}
        }
        .alert("coach.dictation.denied", isPresented: $dictationDenied) {
            Button("coach.ok", role: .cancel) {}
        }
        .onChange(of: photoItem) { _, item in attachPhoto(item) }
        .onChange(of: dictation.transcript) { _, spoken in
            guard dictation.isListening, !spoken.isEmpty else { return }
            model.draft = dictationBase.isEmpty ? spoken : "\(dictationBase) \(spoken)"
        }
        .onDisappear { dictation.stop() }
        .task { await model.watchConnectivity() }
        .onChange(of: container.pendingCoachPrompt, initial: true) { _, prompt in
            guard let prompt else { return }
            model.draft = prompt
            container.pendingCoachPrompt = nil
            inputFocused = true
        }
    }

    // MARK: Toolbar

    /// Both conversation controls share one glass capsule on the trailing side, beside the large title.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { showsThreads = true } label: { Image(systemName: "clock.arrow.circlepath") }
                .accessibilityLabel(Text("coach.threads.title")).accessibilityIdentifier("coach-threads")
            Button {
                dictation.stop()
                model.newConversation()
                model.draft = ""
            } label: { Image(systemName: "square.and.pencil") }
                .disabled(session.messages.isEmpty && model.draft.isEmpty && model.attachment == nil)
                .accessibilityLabel(Text("coach.new")).accessibilityIdentifier("coach-new")
        }
    }

    // MARK: Messages

    @ViewBuilder
    private var messages: some View {
        if session.messages.isEmpty {
            emptyConversation
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Spacing.lg) {
                        ForEach(session.messages) { message in
                            CoachMessageRow(message: message, model: model, activityKey: activityKey(for: message))
                                .id(message.id)
                        }
                        Color.clear.frame(height: 1).id("coach-bottom")
                    }
                    .padding(.horizontal, Spacing.md).padding(.top, Spacing.sm).padding(.bottom, Spacing.md)
                }
                .scrollDismissesKeyboard(.interactively)
                .defaultScrollAnchor(.bottom)
                .onChange(of: session.messages.last?.text) { proxy.scrollTo("coach-bottom", anchor: .bottom) }
                .onChange(of: session.messages.count) { withAnimation { proxy.scrollTo("coach-bottom", anchor: .bottom) } }
            }
        }
    }

    private func activityKey(for message: CoachMessage) -> String? {
        guard message.id == session.messages.last?.id, case .streaming(let key) = session.state else { return nil }
        return key
    }

    /// A fresh conversation: one quiet line, and the composer below does the rest.
    private var emptyConversation: some View {
        VStack(spacing: Spacing.sm) {
            Spacer()
            Text("coach.empty.title")
                .font(DSFont.title).foregroundStyle(DSColor.textPrimary)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("coach-empty")
            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Spacing.lg)
        .contentShape(Rectangle())
        .onTapGesture { inputFocused = false }
    }

    // MARK: Bottom area

    private var bottomArea: some View {
        VStack(spacing: Spacing.sm) {
            if let banner = model.banner { bannerView(banner) }
            if case .failed(let error) = session.state { failure(error) }
            if model.quotaExhausted { quotaExhausted } else { composer }
        }
        .padding(.horizontal, Spacing.md).padding(.top, Spacing.xs).padding(.bottom, Spacing.sm)
    }

    private var offlineBanner: some View {
        Label("coach.offline", systemImage: "wifi.slash")
            .font(DSFont.callout).foregroundStyle(DSColor.warning)
            .frame(maxWidth: .infinity).padding(Spacing.sm)
            .background(DSColor.surface)
            .accessibilityIdentifier("coach-offline")
    }

    /// One glass capsule, as wide as the tab bar under it: attach on the leading edge, the field in the middle, and
    /// dictation / send / stop on the trailing edge, both controls the same size so the capsule is symmetric.
    private var composer: some View { field }

    /// Photo library, camera and files. A plain button with an action list rather than a `Menu`: a menu would morph
    /// out of the composer's glass and take the whole field with it while open.
    private var attachMenu: some View {
        Button { showsAttachOptions = true } label: {
            Image(systemName: "plus")
                .font(.system(.title3, weight: .regular))
                .foregroundStyle(DSColor.textSecondary)
                .frame(width: Self.controlSize, height: Self.controlSize)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(session.isBusy || !model.isOnline)
        .accessibilityLabel(Text("coach.attach"))
        .accessibilityIdentifier("coach-attach")
        .confirmationDialog("coach.attach", isPresented: $showsAttachOptions, titleVisibility: .hidden) {
            Button("coach.attach.photos") { showsPhotos = true }
                .accessibilityIdentifier("coach-attach-photos")
            if CameraPicker.isAvailable {
                Button("coach.attach.camera") { showsCamera = true }
                    .accessibilityIdentifier("coach-attach-camera")
            }
            Button("coach.attach.file") { showsFiles = true }
                .accessibilityIdentifier("coach-attach-file")
        }
    }

    private var field: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let attachment = model.attachment { attachmentPreview(attachment) }
            HStack(alignment: .bottom, spacing: 0) {
                attachMenu
                TextField(dictation.isListening ? "coach.input.listening" : "coach.input.placeholder", text: $model.draft, axis: .vertical)
                    .lineLimit(1...6)
                    .font(DSFont.body)
                    .focused($inputFocused)
                    .padding(.vertical, 13)
                    .accessibilityIdentifier("coach-input")
                trailingControl
            }
            if model.characterCount >= CoachSession.maxMessageLength - 300 {
                Text(verbatim: "\(model.characterCount)/\(CoachSession.maxMessageLength)")
                    .font(DSFont.caption).monospacedDigit()
                    .foregroundStyle(model.isOverLimit ? DSColor.error : DSColor.textTertiary)
                    .padding(.horizontal, Spacing.md).padding(.bottom, Spacing.sm)
                    .accessibilityIdentifier("coach-counter")
            }
        }
        .frame(minHeight: Self.controlSize)
        .glassEffect(Glass.regular, in: RoundedRectangle(cornerRadius: Self.controlSize / 2, style: .continuous))
    }

    /// Dictation while the field is empty, send once there is something to send, stop while the coach answers.
    @ViewBuilder
    private var trailingControl: some View {
        if session.isBusy {
            Button { model.stop() } label: { filledGlyph("stop.fill") }
                .accessibilityLabel(Text("coach.stop")).accessibilityIdentifier("coach-stop")
        } else if model.canSend && !dictation.isListening {
            Button {
                dictation.stop()
                model.send()
            } label: { filledGlyph("arrow.up") }
                .accessibilityLabel(Text("coach.send")).accessibilityIdentifier("coach-send")
                .transition(.scale.combined(with: .opacity))
        } else {
            Button(action: toggleDictation) {
                Image(systemName: dictation.isListening ? "waveform" : "mic")
                    .font(.system(.title3, weight: .regular))
                    .foregroundStyle(dictation.isListening ? DSColor.onAccent : DSColor.textSecondary)
                    .symbolEffect(.variableColor.iterative, isActive: dictation.isListening)
                    .frame(width: 34, height: 34)
                    .background(dictation.isListening ? DSColor.accentFill : .clear, in: Circle())
                    .frame(width: Self.controlSize, height: Self.controlSize)
                    .contentShape(Circle())
            }
            .disabled(!model.isOnline)
            .accessibilityLabel(Text(dictation.isListening ? "coach.dictation.stop" : "coach.dictation"))
            .accessibilityIdentifier("coach-dictation")
        }
    }

    private func filledGlyph(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(.subheadline, weight: .bold))
            .foregroundStyle(DSColor.onAccent)
            .frame(width: 34, height: 34)
            .background(DSColor.accentFill, in: Circle())
            .frame(width: Self.controlSize, height: Self.controlSize)
            .contentShape(Circle())
    }

    /// What waits to go out with the next message; the cross takes it back.
    private func attachmentPreview(_ attachment: CoachAttachment) -> some View {
        HStack(spacing: Spacing.sm) {
            switch attachment {
            case .image(_, let thumbnail):
                if let thumbnail, let image = UIImage(data: thumbnail) {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: 44, height: 44)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
                }
                Text("coach.attach.photo.ready").font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
            case .document(let name, _):
                Image(systemName: "doc.text").font(.title3).foregroundStyle(DSColor.accent)
                    .frame(width: 44, height: 44)
                    .background(DSColor.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
                Text(verbatim: name).font(DSFont.callout).foregroundStyle(DSColor.textPrimary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 0)
            Button { withAnimation(.snappy) { model.attachment = nil } } label: {
                Image(systemName: "xmark.circle.fill").font(.title3).symbolRenderingMode(.hierarchical)
                    .foregroundStyle(DSColor.textSecondary)
                    .frame(width: HitTarget.minimum, height: HitTarget.minimum)
            }
            .accessibilityLabel(Text("coach.attach.remove"))
            .accessibilityIdentifier("coach-attach-remove")
        }
        .padding(.leading, Spacing.sm).padding(.top, Spacing.sm)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coach-attachment")
    }

    /// The day's messages are used up: when it resets, and (free tier) what Pro adds.
    private var quotaExhausted: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Label("coach.quota.exhausted.title", systemImage: "hourglass").font(DSFont.headline)
            if let reset = resetDate {
                Text("coach.quota.exhausted.reset \(reset.formatted(date: .omitted, time: .shortened))")
                    .font(DSFont.callout).foregroundStyle(DSColor.textSecondary)
            }
            if isFree {
                Button { showsPaywall = true } label: { Text("coach.quota.upgrade").frame(maxWidth: .infinity, minHeight: HitTarget.minimum - Spacing.sm) }
                    .buttonStyle(.glassProminent).tint(DSColor.accentFill).accessibilityIdentifier("coach-upgrade")
            }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(Glass.regular, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityIdentifier("coach-quota-exhausted")
    }

    private var resetDate: Date? {
        if case .failed(.quotaExceeded(let reset, _)) = session.state { return reset ?? session.quota?.resetAt }
        return session.quota?.resetAt
    }

    private var isFree: Bool {
        if case .failed(.quotaExceeded(_, let upgrade)) = session.state { return upgrade }
        return session.quota?.tier != .pro
    }

    // MARK: Attachments and dictation

    private func toggleDictation() {
        if !dictation.isListening { dictationBase = model.draft.trimmingCharacters(in: .whitespacesAndNewlines) }
        Task {
            await dictation.toggle(locale: locale)
            if dictation.state == .denied { dictationDenied = true }
        }
    }

    private func attachPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        photoItem = nil
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data),
                  let attachment = await CoachAttachmentReader.image(image) else {
                attachmentFailed = true
                return
            }
            withAnimation(.snappy) { model.attachment = attachment }
        }
    }

    private func cameraDismissed() {
        guard let image = capturedImage else { return }
        capturedImage = nil
        Task {
            guard let attachment = await CoachAttachmentReader.image(image) else {
                attachmentFailed = true
                return
            }
            withAnimation(.snappy) { model.attachment = attachment }
        }
    }

    private func attachFile(_ url: URL) async {
        do {
            let attachment = try await CoachAttachmentReader.document(at: url)
            withAnimation(.snappy) { model.attachment = attachment }
        } catch {
            attachmentFailed = true
        }
    }

    // MARK: Banners and failures

    @ViewBuilder
    private func bannerView(_ banner: CoachModel.Banner) -> some View {
        HStack(spacing: Spacing.sm) {
            switch banner {
            case .applied(let routineId):
                Label("coach.banner.applied", systemImage: "checkmark.circle.fill").foregroundStyle(DSColor.success)
                Spacer()
                if let routineId {
                    Button("coach.banner.open") {
                        model.banner = nil
                        container.requestedRoutine = routineId
                    }
                    .accessibilityIdentifier("coach-open-program")
                }
            case .applyFailed:
                Label("coach.banner.failed", systemImage: "exclamationmark.triangle.fill").foregroundStyle(DSColor.warning)
                Spacer()
            case .memoryRemoved:
                Label("coach.banner.memoryRemoved", systemImage: "trash").foregroundStyle(DSColor.textSecondary)
                Spacer()
            }
            Button { model.banner = nil } label: { Image(systemName: "xmark") }
                .foregroundStyle(DSColor.textTertiary).accessibilityLabel(Text("coach.banner.dismiss"))
        }
        .font(DSFont.callout)
        .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm)
        .glassEffect(Glass.regular, in: Capsule())
        .accessibilityIdentifier("coach-banner")
    }

    @ViewBuilder
    private func failure(_ error: CoachError) -> some View {
        if case .quotaExceeded = error {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(alignment: .top, spacing: Spacing.sm) {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(DSColor.error).accessibilityHidden(true)
                    Text(Self.message(for: error)).font(DSFont.callout).foregroundStyle(DSColor.textPrimary)
                    Spacer(minLength: 0)
                    if error.isRetryable {
                        Button("coach.retry") { model.retry() }.buttonStyle(.glass).accessibilityIdentifier("coach-retry")
                    }
                }
                if case .consentRequired = error, model.canReconsent {
                    // The app has the consent but the server does not (for example it never synced): agree again and
                    // the message that failed goes out again.
                    Button("coach.consent.again") { model.reconsentAndResend() }
                        .buttonStyle(.glassProminent)
                        .accessibilityIdentifier("coach-consent-again")
                }
            }
            .padding(Spacing.md)
            .glassEffect(Glass.regular, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("coach-error")
        }
    }

    static func message(for error: CoachError) -> LocalizedStringKey {
        switch error {
        case .consentRequired: "coach.error.consent"
        case .rateLimited: "coach.error.rateLimited"
        case .duplicateMessage: "coach.error.duplicate"
        case .unavailable: "coach.error.unavailable"
        case .unauthorized: "coach.error.unauthorized"
        case .offline: "coach.error.offline"
        case .timeout: "coach.error.timeout"
        case .quotaExceeded, .cancelled, .invalidResponse, .server: "coach.error.generic"
        }
    }

    /// The attach button and the field share this height, matching the floating tab bar's controls.
    static let controlSize: CGFloat = 48
}
