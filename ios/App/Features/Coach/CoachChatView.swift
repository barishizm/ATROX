import CoachKit
import DesignSystem
import PhotosUI
import SwiftUI

// swiftlint:disable type_body_length

/// The conversation: messages, tool activity, cards, the floating composer, and the failure states.
///
/// The composer is one rounded field over the tab bar: attach on the leading edge, dictation and a filled send / stop
/// button on the trailing edge, each in its own circle. Usage figures live in Settings > AI Coach, not here.
struct CoachChatView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Bindable var model: CoachModel
    @Environment(AppContainer.self) private var container
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsThreads = false
    /// The three starters on an empty conversation; drawn again each time a conversation starts empty.
    @State private var starters = CoachSuggestion.randomThree()
    /// The time-of-day greeting above them, read when the empty conversation appears so it stays put while shown.
    @State private var greetingKey = CoachGreeting.key(for: Date())
    @State private var showsPaywall = false
    @State private var showsAttachOptions = false
    @State private var showsPhotos = false
    @State private var showsFiles = false
    @State private var showsCamera = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var capturedImage: UIImage?
    @State private var attachmentFailed = false
    @State private var dictationDenied = false
    @State private var dictation = SpeechDictation()
    @State private var reader = SpeechReader()
    /// The draft as it was when dictation started; what is spoken is added after it.
    @State private var dictationBase = ""
    @State private var dictated = ""
    @FocusState private var inputFocused: Bool

    private var session: CoachSession { model.session }

    var body: some View {
        VStack(spacing: 0) {
            if !model.isOnline { offlineBanner }
            messages
        }
        // The field has no fill of its own, so the messages fade out before they reach it.
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomArea.background { WorkoutBottomFade() } }
        // Above the composer, and above the keyboard when it is up: the safe area here already ends at either.
        .overlay(alignment: .bottomLeading) { attachLayer }
        .background(alignment: .top) {
            if session.messages.isEmpty, model.threadPage == nil { CoachBackdrop().transition(.opacity) }
        }
        .barsOnPhoto(session.messages.isEmpty && model.threadPage == nil)
        // The keyboard is not part of the safe area for this fill, so nothing black shows behind it.
        .background(DSColor.background.ignoresSafeArea())
        .navigationTitle("shell.tabbar.coach")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbar { toolbar }
        .sheet(isPresented: $showsThreads) {
            NavigationStack { CoachThreadsView(model: model) { showsThreads = false } }
        }
        .sheet(isPresented: $showsPaywall) { PaywallSheet(feature: .coachUnlimited) }
        .photosPicker(
            isPresented: $showsPhotos, selection: $photoItems, maxSelectionCount: max(1, model.photoSlotsLeft),
            selectionBehavior: .ordered, matching: .images
        )
        .fileImporter(isPresented: $showsFiles, allowedContentTypes: CoachAttachmentReader.fileTypes) { result in
            guard case .success(let url) = result else { return }
            Task { await attachFile(url) }
        }
        .fullScreenCover(isPresented: $showsCamera, onDismiss: cameraDismissed) {
            CameraPicker { image in
                capturedImage = image
                showsCamera = false
            }
        }
        .alert("coach.attach.failed", isPresented: $attachmentFailed) {
            Button("coach.ok", role: .cancel) {}
        }
        .alert("coach.dictation.denied", isPresented: $dictationDenied) {
            Button("coach.ok", role: .cancel) {}
        }
        .onChange(of: photoItems) { _, items in attachPhotos(items) }
        .onChange(of: dictation.transcript) { _, spoken in
            guard dictation.isListening, !spoken.isEmpty else { return }
            dictated = dictationBase.isEmpty ? spoken : "\(dictationBase) \(spoken)"
            model.draft = dictated
        }
        // Something was corrected by hand: the next spoken words would be written over it.
        .onChange(of: model.draft) { _, new in if dictation.isListening, new != dictated { dictation.stop() } }
        .onDisappear {
            dictation.stop()
            reader.stop()
        }
        .modifier(CoachAnnouncements(state: session.state, banner: model.banner))
        .task { await model.watchConnectivity() }
        .task { await model.refreshName() }
        .onChange(of: container.pendingCoachPrompt, initial: true) { _, prompt in
            guard let prompt else { return }
            model.draft = prompt
            container.pendingCoachPrompt = nil
            inputFocused = true
        }
    }

    // MARK: Toolbar

    /// Two separate, plain controls: past conversations on the leading side, a new chat on the trailing side.
    /// No shared glass capsule behind them (the app no longer draws Liquid Glass chrome). White over the photograph of an empty chat, blue after that.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button { showsThreads = true } label: { Image(systemName: "clock.arrow.circlepath") }
                .tint(session.messages.isEmpty ? .white : DSColor.accent)
                .accessibilityLabel(Text("coach.threads.title")).accessibilityIdentifier("coach-threads")
        }
        .sharedBackgroundVisibility(.hidden)
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                dictation.stop()
                model.newConversation()
                model.draft = ""
            } label: { Image(systemName: "square.and.pencil") }
                .disabled(session.messages.isEmpty && model.draft.isEmpty && model.attachments.isEmpty && model.threadPage == nil)
                .tint(session.messages.isEmpty ? .white : DSColor.accent)
                .accessibilityLabel(Text("coach.new")).accessibilityIdentifier("coach-new")
        }
        .sharedBackgroundVisibility(.hidden)
    }

    // MARK: Messages

    @ViewBuilder
    private var messages: some View {
        if let page = model.threadPage {
            Group {
                switch page {
                case .loading: LoadingState()
                case .failed: ErrorState(message: "coach.thread.failed") { model.reopen() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if session.messages.isEmpty {
            emptyConversation
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: Spacing.lg) {
                        ForEach(session.messages) { message in
                            CoachMessageRow(
                                message: message, model: model, activityKey: activityKey(for: message), reader: reader
                            )
                                .id(message.id)
                        }
                        Color.clear.frame(height: 1).id("coach-bottom")
                    }
                    .padding(.horizontal, Spacing.md).padding(.top, Spacing.sm).padding(.bottom, Spacing.md)
                }
                .scrollDismissesKeyboard(.interactively)
                .defaultScrollAnchor(.bottom)
                .onChange(of: session.messages.last?.text) { proxy.scrollTo("coach-bottom", anchor: .bottom) }
                .onChange(of: session.messages.count) { withMotion { proxy.scrollTo("coach-bottom", anchor: .bottom) } }
                // A plan card arrives after the text; its buttons are what the answer leads to.
                .onChange(of: session.messages.last?.proposals.count) { withMotion { proxy.scrollTo("coach-bottom", anchor: .bottom) } }
            }
        }
    }

    private func activityKey(for message: CoachMessage) -> String? {
        guard message.id == session.messages.last?.id, case .streaming(let key) = session.state else { return nil }
        return key
    }

    /// A fresh conversation: one quiet line and three starter prompts; a tap sends the full prompt at once.
    private var emptyConversation: some View {
        // Scrolls only when large text leaves no room for all of it.
        ViewThatFits(in: .vertical) {
            starterList
            ScrollView { starterList.padding(.vertical, Spacing.lg) }
        }
        .contentShape(Rectangle())
        .onTapGesture { inputFocused = false }
        .onAppear {
            starters = CoachSuggestion.randomThree()
            greetingKey = CoachGreeting.key(for: Date())
        }
    }

    private var starterList: some View {
        VStack(spacing: Spacing.lg) {
            Spacer()
            Text(verbatim: CoachGreeting.text(key: greetingKey, firstName: model.firstName, locale: locale))
                // Handwritten, to feel like a note from the coach; scales with Dynamic Type like a title.
                .font(DSFont.handwriting)
                .foregroundStyle(DSColor.textPrimary)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("coach-empty")
            VStack(spacing: Spacing.sm) {
                ForEach(starters) { suggestionRow($0) }
            }
        }
        .padding(.bottom, Spacing.lg)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Spacing.md)
    }

    private func suggestionRow(_ suggestion: CoachSuggestion) -> some View {
        Button {
            inputFocused = false
            dictation.stop()
            model.sendSuggestion(suggestion)
        } label: {
            HStack(spacing: Spacing.md) {
                // The largest text needs the whole width for the words.
                if !typeSize.isAccessibilitySize {
                    Image(systemName: suggestion.systemImage).font(DSFont.icon(.regular)).foregroundStyle(DSColor.accent)
                        .frame(width: 24).accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(suggestion.titleKey).font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                    Text(suggestion.subtitleKey).font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                }
                .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right").font(DSFont.icon(.small))
                    .foregroundStyle(DSColor.textTertiary).accessibilityHidden(true)
            }
            .padding(.horizontal, Spacing.md).padding(.vertical, Spacing.sm + 2)
            .frame(maxWidth: .infinity, minHeight: HitTarget.minimum, alignment: .leading)
            .background(DSColor.background.opacity(0.55), in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .lightRim(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!model.canSendSuggestion)
        .accessibilityIdentifier("coach-suggestion")
    }

    // MARK: Bottom area

    private var bottomArea: some View {
        VStack(spacing: Spacing.sm) {
            if let banner = model.banner { bannerView(banner) }
            if case .failed(let error) = session.state { failure(error) }
            if model.quotaExhausted { quotaExhausted } else { composer }
        }
        .padding(.horizontal, Spacing.md).padding(.top, Spacing.xs).padding(.bottom, Spacing.lg)
    }

    private var offlineBanner: some View {
        Label("coach.offline", systemImage: "wifi.slash")
            .font(DSFont.subheadline).foregroundStyle(DSColor.warning)
            .frame(maxWidth: .infinity).padding(Spacing.sm)
            .background(DSColor.surface)
            .accessibilityIdentifier("coach-offline")
    }

    /// One rounded field: attach on the leading edge, the text in the middle, dictation and send / stop on the
    /// trailing edge, every control the same circle size so the field is symmetric.
    private var composer: some View { field }

    /// Opens the attach panel. A plain button, not a `Menu`: a menu would morph out of the composer's glass and take
    /// the field with it, while the panel opens over the composer's corner and leaves the field (and keyboard) as is.
    private var attachMenu: some View {
        Button { setAttachPanel(!showsAttachOptions) } label: {
            Image(systemName: "plus")
                .font(DSFont.icon(.regular, weight: .regular))
                .foregroundStyle(DSColor.textPrimary)
                .frame(width: Self.controlSize, height: Self.controlSize)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(session.isBusy || !model.isOnline)
        .accessibilityLabel(Text("coach.attach"))
        .accessibilityIdentifier("coach-attach")
    }

    private var attachAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.42, dampingFraction: 0.86)
    }

    private func setAttachPanel(_ open: Bool) {
        withMotion(attachAnimation) { showsAttachOptions = open }
    }

    /// Picks after the panel has started closing, so the picker does not appear on top of a moving panel.
    private func pick(_ action: @escaping () -> Void) {
        setAttachPanel(false)
        Task {
            try? await Task.sleep(for: .milliseconds(180))
            action()
        }
    }

    /// The panel grows out of the "+" corner; a tap anywhere else closes it.
    private var attachLayer: some View {
        // The stack is always there: a transition only runs on a view inserted into a container that already exists,
        // so the panel must not ride in on a parent that appears with it.
        ZStack(alignment: .bottomLeading) {
            if showsAttachOptions {
                Color.clear
                    .contentShape(Rectangle())
                    .ignoresSafeArea()
                    .onTapGesture { setAttachPanel(false) }
                    .accessibilityHidden(true)
                attachPanel
                    .padding(.leading, Spacing.md)
                    .padding(.bottom, Spacing.sm)
                    // A small bubble on the "+" that swells into the panel, and shrinks back into it on close.
                    .transition(reduceMotion
                        ? .opacity
                        : .scale(scale: 0.08, anchor: Self.bubbleAnchor).combined(with: .opacity))
            }
        }
    }

    /// The attach menu: large icon circles and labels on one flat rounded sheet with the composer's rim of light.
    private var attachPanel: some View {
        VStack(alignment: .leading, spacing: Spacing.lg - Spacing.xs) {
            if CameraPicker.isAvailable {
                attachRow("coach.attach.camera", symbol: "camera", id: "coach-attach-camera") { pick { showsCamera = true } }
                    .disabled(model.photoSlotsLeft == 0)
            }
            attachRow("coach.attach.photos", symbol: "photo", id: "coach-attach-photos") { pick { showsPhotos = true } }
                .disabled(model.photoSlotsLeft == 0)
            attachRow("coach.attach.file", symbol: "paperclip", id: "coach-attach-file") { pick { showsFiles = true } }
            attachRow(
                "coach.attach.think", symbol: "brain", id: "coach-attach-think", isOn: model.thinkHarder, action: toggleThinkHarder
            )
        }
        .padding(.horizontal, Spacing.lg).padding(.vertical, Spacing.lg)
        // A bubble of fixed width over the page: larger, its words would be cut off.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(width: 280, alignment: .leading)
        .dsSurface(RoundedRectangle(cornerRadius: Self.panelRadius, style: .continuous))
        .lightRim(RoundedRectangle(cornerRadius: Self.panelRadius, style: .continuous))
        .shadow(color: .black.opacity(0.45), radius: 30, y: 12)
        .accessibilityElement(children: .contain)
        .screenIdentifier("coach-attach-panel")
    }

    private static let panelRadius: CGFloat = 40
    /// Where the "+" sits inside the open panel (bottom-left corner), so the bubble grows out of the button itself.
    private static let bubbleAnchor = UnitPoint(x: 0.08, y: 0.83)

    /// Think harder stays where it is: it switches on (or off) and the panel closes; free accounts see the paywall.
    private func toggleThinkHarder() {
        guard model.canThinkHarder else {
            pick { showsPaywall = true }
            return
        }
        model.thinkHarder.toggle()
        setAttachPanel(false)
    }

    private func attachRow(
        _ title: LocalizedStringKey, symbol: String, id: String, isOn: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.md + Spacing.xs) {
                Image(systemName: symbol)
                    .font(DSFont.icon(.large, weight: .regular))
                    .foregroundStyle(isOn ? DSColor.onAccent : DSColor.textPrimary)
                    .frame(width: 48, height: 48)
                    // No circle at rest; it fills with the accent only while the option is on.
                    .background(isOn ? DSColor.accentFill : .clear, in: Circle())
                Text(title).font(DSFont.body).foregroundStyle(DSColor.textPrimary)
                    .lineLimit(2).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if isOn {
                    Image(systemName: "checkmark").font(DSFont.icon(.regular)).foregroundStyle(DSColor.accentFill)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// Shown in the composer while "Think harder" is on; tapping it turns it off.
    private var thinkChip: some View {
        Button { model.thinkHarder = false } label: {
            HStack(spacing: Spacing.xs) {
                Image(systemName: "brain").font(DSFont.icon(.small))
                Text("coach.attach.think").font(DSFont.footnote.weight(.semibold))
                Image(systemName: "xmark").font(DSFont.icon(.tiny, weight: .bold)).foregroundStyle(DSColor.textSecondary)
            }
            .foregroundStyle(DSColor.accentFill)
            .padding(.horizontal, Spacing.sm + 2).padding(.vertical, Spacing.xs + 2)
            .background(DSColor.accentFill.opacity(0.15), in: DSButtonShape())
            .frame(minHeight: HitTarget.minimum)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("coach.attach.think.off"))
        .accessibilityIdentifier("coach-think-chip")
        .padding(.horizontal, Spacing.md).padding(.top, Spacing.xs)
    }

    private var field: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !model.attachments.isEmpty { attachmentStrip }
            if model.thinkHarder && model.canThinkHarder { thinkChip }
            HStack(alignment: .bottom, spacing: Spacing.sm) {
                attachMenu
                TextField(dictation.isListening ? "coach.input.listening" : "coach.input.placeholder", text: $model.draft, axis: .vertical)
                    .lineLimit(1...6)
                    .font(DSFont.body)
                    .focused($inputFocused)
                    .padding(.vertical, 11)
                    .padding(.leading, Spacing.xs)
                    .accessibilityIdentifier("coach-input")
                // The two touch areas overlap a little so the microphone sits close to send.
                HStack(spacing: -8) {
                    dictationControl
                    sendControl
                }
            }
            .padding(Self.inset)
            // Between three buttons; larger, not even the prompt fits. The conversation itself has no such limit.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            if model.characterCount >= CoachSession.maxMessageLength - 300 {
                Text(verbatim: "\(model.characterCount)/\(CoachSession.maxMessageLength)")
                    .font(DSFont.footnote).monospacedDigit()
                    .foregroundStyle(model.isOverLimit ? DSColor.error : DSColor.textTertiary)
                    .padding(.horizontal, Spacing.md).padding(.bottom, Spacing.sm)
                    .accessibilityIdentifier("coach-counter")
            }
        }
        .background(DSColor.background, in: RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
        .lightRim(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Self.cornerRadius, style: .continuous))
        .onTapGesture { inputFocused = true }
    }

    /// Dictation, in its own tinted circle; it fills with the accent while listening.
    private var dictationControl: some View {
        Button(action: toggleDictation) {
            Image(systemName: dictation.isListening ? "waveform" : "mic")
                .font(DSFont.icon(.regular, weight: .regular))
                .foregroundStyle(dictation.isListening ? DSColor.onAccent : DSColor.textPrimary)
                .symbolEffect(.variableColor.iterative, isActive: dictation.isListening)
                .frame(width: Self.controlSize, height: Self.controlSize)
                .background(Circle().fill(dictation.isListening ? DSColor.accentFill : .clear).padding(Self.circleInset))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!model.isOnline || session.isBusy)
        .accessibilityLabel(Text(dictation.isListening ? "coach.dictation.stop" : "coach.dictation"))
        .accessibilityIdentifier("coach-dictation")
    }

    /// The filled button on the trailing edge: stop while the coach answers, send otherwise (dimmed until there is
    /// something to send).
    @ViewBuilder
    private var sendControl: some View {
        if session.isBusy {
            Button { model.stop() } label: { filledGlyph("stop.fill") }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("coach.stop")).accessibilityIdentifier("coach-stop")
        } else {
            let canSend = model.canSend && !dictation.isListening
            Button {
                dictation.stop()
                model.send()
            } label: { filledGlyph("arrow.up", resting: !canSend) }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .dsAnimation(DSMotion.move, value: canSend)
                .accessibilityLabel(Text("coach.send")).accessibilityIdentifier("coach-send")
        }
    }

    /// `resting`: nothing to send yet. A soft tint of the accent, not a faded white, so the button still reads as send.
    private func filledGlyph(_ name: String, resting: Bool = false) -> some View {
        Image(systemName: name)
            .font(DSFont.icon(.small, weight: .bold))
            .foregroundStyle(resting ? DSColor.textPrimary.opacity(0.75) : DSColor.background)
            .frame(width: Self.controlSize, height: Self.controlSize)
            .background(Circle().fill(resting ? DSColor.accentFill.opacity(0.55) : DSColor.textPrimary).padding(Self.circleInset))
            .contentShape(Circle())
    }

    /// What waits to go out with the next message: photo tiles and the file, each with its own remove button, and a
    /// count against the account's photo limit.
    private var attachmentStrip: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.sm) {
                    ForEach(Array(model.attachments.enumerated()), id: \.offset) { index, attachment in
                        attachmentTile(attachment)
                            .overlay(alignment: .topTrailing) { removeButton(index) }
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, Spacing.md).padding(.top, Spacing.md)
            }
            if model.photoCount > 0 {
                Text("coach.attach.photos.count \(model.photoCount) \(model.maxPhotos)")
                    .font(DSFont.footnote).monospacedDigit().foregroundStyle(DSColor.textTertiary)
                    .padding(.horizontal, Spacing.md)
                    .accessibilityIdentifier("coach-attach-count")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("coach-attachment")
    }

    @ViewBuilder
    private func attachmentTile(_ attachment: CoachAttachment) -> some View {
        switch attachment {
        case .image(_, let thumbnail):
            Group {
                if let thumbnail, let image = UIImage(data: thumbnail) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    DSColor.surfaceRaised
                }
            }
            .frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
            .accessibilityLabel(Text("coach.attach.photo.sent"))
        case .document(let name, _):
            HStack(spacing: Spacing.sm) {
                Image(systemName: "doc.text").font(DSFont.icon(.large, weight: .regular)).foregroundStyle(DSColor.accent)
                Text(verbatim: name).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary).lineLimit(1).truncationMode(.middle)
            }
            .padding(.horizontal, Spacing.md)
            .frame(maxWidth: 200, minHeight: 64)
            .background(DSColor.surfaceRaised, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        }
    }

    private func removeButton(_ index: Int) -> some View {
        Button { withMotion(DSMotion.move) { model.removeAttachment(at: index) } } label: {
            Image(systemName: "xmark.circle.fill").font(DSFont.icon(.regular, weight: .regular)).symbolRenderingMode(.palette)
                .foregroundStyle(DSColor.onAccent, Color.black.opacity(0.65))
                .frame(width: HitTarget.minimum, height: HitTarget.minimum)
        }
        .offset(x: 14, y: -14)
        .accessibilityLabel(Text("coach.attach.remove"))
        .accessibilityIdentifier("coach-attach-remove")
    }

    /// The day's messages are used up: when it resets, and (free tier) what Pro adds.
    private var quotaExhausted: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Label("coach.quota.exhausted.title", systemImage: "hourglass").font(DSFont.headline)
            if let reset = resetDate {
                Text("coach.quota.exhausted.reset \(reset.formatted(date: .omitted, time: .shortened))")
                    .font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
            }
            if isFree {
                Button { showsPaywall = true } label: { Text("coach.quota.upgrade").frame(maxWidth: .infinity, minHeight: HitTarget.minimum - Spacing.sm) }
                    .buttonStyle(.borderedProminent).buttonBorderShape(.dsButton).tint(DSColor.accentFill).accessibilityIdentifier("coach-upgrade")
            }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .coachPanel()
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
        if !dictation.isListening {
            reader.stop()
            dictationBase = model.draft.trimmingCharacters(in: .whitespacesAndNewlines)
            dictated = model.draft
        }
        Task {
            await dictation.toggle(locale: locale)
            if dictation.state == .denied { dictationDenied = true }
        }
    }

    private func attachPhotos(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        photoItems = []
        Task {
            var prepared: [CoachAttachment] = []
            for item in items {
                guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data),
                      let attachment = await CoachAttachmentReader.image(image) else { continue }
                prepared.append(attachment)
            }
            if prepared.isEmpty { attachmentFailed = true }
            withMotion(DSMotion.move) { model.attach(prepared) }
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
            withMotion(DSMotion.move) { model.attach([attachment]) }
        }
    }

    private func attachFile(_ url: URL) async {
        do {
            let attachment = try await CoachAttachmentReader.document(at: url)
            withMotion(DSMotion.move) { model.attach([attachment]) }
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
                    Button {
                        model.banner = nil
                        container.requestedRoutine = routineId
                    } label: {
                        Text("coach.banner.open").frame(minHeight: HitTarget.minimum).contentShape(.rect)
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
            Button { model.banner = nil } label: {
                Image(systemName: "xmark").frame(width: HitTarget.minimum, height: HitTarget.minimum).contentShape(.rect)
            }
                .foregroundStyle(DSColor.textTertiary).accessibilityLabel(Text("coach.banner.dismiss"))
        }
        .font(DSFont.subheadline)
        .padding(.leading, Spacing.md).padding(.trailing, Spacing.xs)
        .coachPanel(Capsule())
        .screenIdentifier("coach-banner")
    }

    @ViewBuilder
    private func failure(_ error: CoachError) -> some View {
        if case .quotaExceeded = error {
            EmptyView()
        } else {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                HStack(alignment: .top, spacing: Spacing.sm) {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(DSColor.error).accessibilityHidden(true)
                    Text(LocalizedStringKey(CoachAnnouncements.key(for: error))).font(DSFont.subheadline).foregroundStyle(DSColor.textPrimary)
                    Spacer(minLength: 0)
                    if error.isRetryable {
                        Button("coach.retry") { model.retry() }.buttonStyle(.bordered).buttonBorderShape(.dsButton).accessibilityIdentifier("coach-retry")
                    }
                }
                if case .consentRequired = error, model.canReconsent {
                    // The app has the consent but the server does not (for example it never synced): agree again and
                    // the message that failed goes out again.
                    Button("coach.consent.again") { model.reconsentAndResend() }
                        .buttonStyle(.borderedProminent).buttonBorderShape(.dsButton)
                        .accessibilityIdentifier("coach-consent-again")
                }
            }
            .padding(Spacing.md)
            .coachPanel()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("coach-error")
        }
    }

    /// Hit area of every composer control (the accessibility minimum); the drawn circle sits `circleInset` inside it,
    /// so it reads as 34pt. With `inset` around the row the one-line field is 48pt tall.
    static let controlSize: CGFloat = 44
    static let circleInset: CGFloat = 5
    static let inset: CGFloat = 2
    static let cornerRadius: CGFloat = 24
}
