import DataKit
import DesignSystem
import SwiftUI

/// The card styles side by side to swipe through, what to show on them, and the share buttons (P084).
struct ShareCardSheet: View {
    let content: ShareCardContent
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(AppContainer.self) private var container
    @State private var options = ShareCardOptions()
    @State private var page: ShareCardStyle? = .photo
    @State private var image: UIImage?
    @State private var png: Data?
    @State private var showsPaywall = false
    @State private var copied = 0

    private var isLocked: Bool {
        options.style.isPro && FeatureGate.isLocked(.advancedShareCards, isPro: container.purchases.isPro)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Spacing.lg) {
                    Picker("share.format", selection: $options.format) {
                        Text("share.format.story").tag(ShareCardOptions.Format.story)
                        Text("share.format.square").tag(ShareCardOptions.Format.square)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, Spacing.md)
                    .accessibilityIdentifier("share-format")
                    carousel
                    names
                    switches.padding(.horizontal, Spacing.md)
                }
                .padding(.vertical, Spacing.md)
            }
            .workoutScreen()
            .safeAreaInset(edge: .bottom, spacing: 0) { actions }
            .navigationTitle("share.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("common.close") { dismiss() } }
                .sharedBackgroundVisibility(.hidden)
            }
            .task(id: options) {
                png = nil
                image = ShareCardRenderer.image(content: content, options: options, locale: locale)
                guard let made = image else { return }
                let data = await Task.detached(priority: .userInitiated) { made.pngData() }.value
                if !Task.isCancelled { png = data }
            }
            #if DEBUG
            .task { if let name = UserDefaults.standard.string(forKey: "debug-style") { page = ShareCardStyle(rawValue: name) } }
            #endif
            .onChange(of: page) { _, style in if let style { options.style = style } }
            .sensoryFeedback(.selection, trigger: options.style)
            .sensoryFeedback(.success, trigger: copied)
        }
        .sheet(isPresented: $showsPaywall) { PaywallSheet(feature: .advancedShareCards) }
        .accessibilityIdentifier("share-sheet")
    }

    // MARK: Styles

    private var carousel: some View {
        let size = options.format.size
        let width: CGFloat = options.format == .story ? 232 : 280  // the next style looks in from the side
        return ScrollView(.horizontal) {
            HStack(spacing: Spacing.md) {
                ForEach(content.styles) { style in
                    preview(style, scale: width / size.width)
                        .frame(width: width, height: size.height * width / size.width)
                        .carouselCard()
                        .id(style)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $page, anchor: .center)
        .contentMargins(.horizontal, max((containerWidth - width) / 2, Spacing.md), for: .scrollContent)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { containerWidth = $0 }
        .dsAnimation(DSMotion.move, value: options.format)
    }

    @State private var containerWidth: CGFloat = 390

    private func preview(_ style: ShareCardStyle, scale: CGFloat) -> some View {
        var shown = options
        shown.style = style
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        let size = options.format.size
        return ShareCardView(content: content, options: shown)
            .environment(\.locale, locale)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: size.width * scale, height: size.height * scale, alignment: .topLeading)
            .background { if style == .clear { yourPhoto } }
            .clipShape(shape)
            .overlay(shape.strokeBorder(DSColor.separator, lineWidth: 1))
            .overlay(alignment: .bottomTrailing) {
                if style.isPro, !container.purchases.isPro {
                    Label("share.style.pro", systemImage: "lock.fill").font(DSFont.footnote.weight(.bold))
                        .foregroundStyle(DSColor.onAccent)
                        .padding(.horizontal, Spacing.sm).padding(.vertical, Spacing.xs)
                        .background(DSColor.accentFill, in: Capsule())
                        .padding(Spacing.sm)
                }
            }
            .contentShape(shape)
            .onTapGesture { withMotion(DSMotion.move) { page = style } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("share.preview.a11y"))
            .accessibilityValue(Text(Self.title(style)))
            .accessibilityAddTraits(options.style == style ? [.isButton, .isSelected] : .isButton)
    }

    /// Stands in for the photo or video the clear card will lie on.
    private var yourPhoto: some View {
        TrainingArt.locker.image.resizable().scaledToFill().blur(radius: 6).opacity(0.55).background(.black)
            .overlay {
                Text("share.style.clear.hint").font(DSFont.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.8))
                    .multilineTextAlignment(.center).padding(Spacing.md)
            }
    }

    private var names: some View {
        HStack(spacing: Spacing.lg) {
            ForEach(content.styles) { style in
                let isOn = options.style == style
                Button { withMotion(DSMotion.move) { page = style } } label: {
                    Text(Self.title(style)).font(DSFont.subheadline.weight(isOn ? .bold : .regular)).lineLimit(1)
                        // Four names share one line.
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .foregroundStyle(isOn ? DSColor.textPrimary : DSColor.textSecondary)
                        .frame(minHeight: HitTarget.minimum)
                        .overlay(alignment: .bottom) {
                            Capsule().fill(DSColor.accent).frame(height: 3).opacity(isOn ? 1 : 0).offset(y: -Spacing.xs)
                        }
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("share-style-\(style.rawValue)")
            }
        }
        .dsAnimation(DSMotion.state, value: options.style)
    }

    private static func title(_ style: ShareCardStyle) -> LocalizedStringKey {
        switch style {
        case .photo: "share.style.photo"
        case .night: "share.style.night"
        case .figure: "share.style.figure"
        case .clear: "share.style.clear"
        }
    }

    @ViewBuilder private var switches: some View {
        VStack(spacing: Spacing.xs) {
            if let name = content.displayName, !name.isEmpty {
                Toggle("share.option.name", isOn: $options.showsName)
            }
            if content.bodyweightText != nil {
                Toggle("share.option.bodyweight", isOn: $options.showsBodyweight)
            }
            if content.referenceLabel != nil {
                Toggle("share.option.reference", isOn: $options.showsReference)
            }
        }
        .tint(DSColor.accentFill)
    }

    // MARK: Sending

    private var actions: some View {
        VStack(spacing: Spacing.sm) {
            if isLocked {
                PrimaryButton("share.unlock", systemImage: "lock.open.fill") { showsPaywall = true }
                    .accessibilityIdentifier("share-unlock")
            } else if let image, let png {
                ShareLink(
                    item: ShareCardFile(png: png), preview: SharePreview(Text("share.title"), image: Image(uiImage: image))
                ) {
                    Label("share.action", systemImage: "square.and.arrow.up").font(DSFont.headline)
                        .foregroundStyle(DSColor.onAccent)
                        .frame(maxWidth: .infinity, minHeight: HitTarget.button)
                        .dsAccentSurface(DSButtonShape())
                        .contentShape(DSButtonShape())
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityIdentifier("share-link")
                .simultaneousGesture(TapGesture().onEnded { AppAnalytics.shared.send(.shareCompleted(target: .shareSheet)) })
                if InstagramStories.isAvailable {
                    SecondaryButton("share.instagram", systemImage: "camera") {
                        AppAnalytics.shared.send(.shareCompleted(target: .instagramStories))
                        InstagramStories.share(png, asSticker: options.style == .clear)
                    }
                    .accessibilityIdentifier("share-instagram")
                } else if options.style == .clear {
                    SecondaryButton("share.copy", systemImage: copied > 0 ? "checkmark" : "doc.on.doc") {
                        UIPasteboard.general.setData(png, forPasteboardType: "public.png")
                        copied += 1
                    }
                    .accessibilityIdentifier("share-copy")
                }
            } else {
                ProgressView().frame(minHeight: HitTarget.button)
            }
        }
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm + 4)
        .background(alignment: .top) {
            DSColor.background.ignoresSafeArea()
                .overlay(alignment: .top) { Rectangle().fill(DSColor.separator).frame(height: 1) }
        }
    }
}

/// A toolbar / inline button that opens the share sheet for `content`.
struct ShareCardButton: View {
    let content: ShareCardContent?
    @State private var isPresented = false

    var body: some View {
        if let content {
            Button {
                isPresented = true
            } label: {
                Label("share.action", systemImage: "square.and.arrow.up")
                    .frame(minWidth: HitTarget.minimum, minHeight: HitTarget.minimum)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("share-card-button")
            .sheet(isPresented: $isPresented) { ShareCardSheet(content: content) }
        }
    }
}
