import DataKit
import DesignSystem
import SwiftUI

/// The recap full screen. It turns its pages by itself; a touch on the right or left turns them by hand, a held finger
/// keeps the page, a pull down closes. With Reduce Motion or VoiceOver the pages wait for the reader.
struct RecapStoryView: View {
    let period: RecapPeriod
    /// Opened from the invitation on Today, which goes away with it. A year looked up in June is not the year's end.
    var isInvited = false
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State private var model: RecapModel?
    @State private var failed = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let model {
                RecapPlayer(model: model) { dismiss() }
            } else if failed {
                VStack(spacing: Spacing.lg) {
                    ErrorState(message: "recap.error") { Task { await load() } }
                    Button("common.close") { dismiss() }.frame(minHeight: HitTarget.minimum)
                }
            } else {
                LoadingState()
            }
        }
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        .task { await load() }
        .accessibilityIdentifier("recap")
    }

    private func load() async {
        failed = false
        model = await container.makeRecapModel(period)
        failed = model == nil
        #if DEBUG
        for _ in 0..<UserDefaults.standard.integer(forKey: "debug-page") { model?.next() }
        #endif
        if model != nil, isInvited || period.end <= .now { RecapSeen.insert(period) }
    }
}

private struct RecapPlayer: View {
    let model: RecapModel
    let close: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    @State private var heldSince: Date?
    @State private var isSharing = false
    @State private var pull: CGFloat = 0
    @State private var width: CGFloat = 390

    private var isRunning: Bool { heldSince == nil && !isSharing && !reduceMotion && !voiceOver && scenePhase == .active && !model.isLast }

    var body: some View {
        ZStack(alignment: .top) {
            touchArea
            RecapPageView(model: model, isSharing: $isSharing, close: close)
                .id(model.index)
                .transition(.opacity)
                .allowsHitTesting(model.isLast)
            VStack(spacing: Spacing.xs) {
                RecapSegments(model: model)
                HStack {
                    Text(verbatim: "ATROX").font(DSFont.headline).foregroundStyle(.white)
                        .accessibilityHidden(true)
                    Spacer()
                    Button(action: close) {
                        Image(systemName: "xmark").font(DSFont.icon(.regular, weight: .regular)).foregroundStyle(.white)
                            .frame(width: HitTarget.minimum, height: HitTarget.minimum, alignment: .trailing).contentShape(Rectangle())
                    }
                    .accessibilityLabel(Text("common.close"))
                    .accessibilityIdentifier("recap-close")
                }
            }
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.sm)
            // Out of the way while the page is held to be read.
            .opacity(heldSince == nil ? 1 : 0.25)
            .dsAnimation(DSMotion.state, value: heldSince == nil)
        }
        .dsAnimation(DSMotion.state, value: model.index)
        .offset(y: pull)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .task(id: isRunning) { await run() }
        // A call or a system gesture ends a touch without telling: the page must not stand still for ever.
        .onChange(of: scenePhase) { _, _ in (heldSince, pull) = (nil, 0) }
        .sensoryFeedback(.selection, trigger: model.index)
        .sheet(isPresented: $isSharing) { ShareCardSheet(content: model.shareContent) }
    }

    private func run() async {
        guard isRunning else { return }
        #if DEBUG
        // `-debug-page 3`: that page stands still for a picture.
        guard UserDefaults.standard.object(forKey: "debug-page") == nil else { return }
        #endif
        var last = Date.now
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(33))
            guard !Task.isCancelled else { return }
            let now = Date.now
            // A stutter must not skip a page.
            model.tick(min(now.timeIntervalSince(last), 0.1))
            last = now
        }
    }

    private var touchArea: some View {
        Color.black.ignoresSafeArea()
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if heldSince == nil { heldSince = .now }
                        pull = max(0, value.translation.height - 12) * 0.6
                    }
                    .onEnded { value in
                        let held = heldSince.map { Date.now.timeIntervalSince($0) } ?? 0
                        heldSince = nil
                        if value.translation.height > 110 { return close() }
                        withMotion(DSMotion.move) { pull = 0 }
                        let moved = value.translation
                        if moved.width < -50 { model.next() } else if moved.width > 50 { model.back() } else if held < 0.3, abs(moved.height) < 20 {
                            if value.startLocation.x < width * 0.3 { model.back() } else { model.next() }
                        }
                    }
            )
            .accessibilityHidden(true)
    }
}

/// One bar per page, as people know it from stories. For VoiceOver it is the control that turns the pages.
private struct RecapSegments: View {
    let model: RecapModel

    var body: some View {
        HStack(spacing: Spacing.xs) {
            ForEach(model.pages.indices, id: \.self) { index in
                Capsule().fill(.white.opacity(0.28))
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            let filled = index < model.index ? 1 : index == model.index ? min(model.progress, 1) : 0
                            Capsule().fill(.white).frame(width: proxy.size.width * filled)
                        }
                    }
                    .clipShape(Capsule())
                    .frame(height: 3)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("recap.pages"))
        .accessibilityValue(Text("recap.page \(model.index + 1) \(model.pages.count)"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: model.next()
            case .decrement: model.back()
            @unknown default: break
            }
        }
        .accessibilityIdentifier("recap-pages")
    }
}

// MARK: - Ways in

/// On the Today page while there is something new to look back on.
struct RecapInvite: View {
    let trainedDays: Set<Int>
    @Environment(\.locale) private var locale
    @State private var opened: RecapPeriod?
    @State private var seen = 0

    private var period: RecapPeriod? {
        _ = seen
        return RecapPeriod.suggested(on: .now, trainedDays: trainedDays) { RecapSeen.contains($0) }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let period { card(period) }
        }
        .padding(.bottom, period == nil ? -Spacing.lg : 0)  // takes back the page's spacing while empty
        .fullScreenCover(item: $opened, onDismiss: { withMotion(DSMotion.move) { seen += 1 } }) { RecapStoryView(period: $0, isInvited: true) }
    }

    private func card(_ period: RecapPeriod) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        return Button { opened = period } label: {
            HStack(alignment: .bottom, spacing: Spacing.md) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: RecapWords.title(period, locale: locale)).dsHero(.number).foregroundStyle(.white)
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text(period.kind == .year ? "recap.invite.year" : "recap.invite.month").font(DSFont.headline).foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "play.fill").font(DSFont.icon(.large, weight: .regular)).foregroundStyle(.black)
                    .frame(width: 52, height: 52).background(.white, in: Circle()).accessibilityHidden(true)
            }
            .padding(Spacing.md)
            .padding(.top, Spacing.xxl)
            .background {
                Color.black.overlay { TrainingArt.clap.image.resizable().scaledToFill() }
                    .overlay { LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.85)], startPoint: .top, endPoint: .bottom) }
                    .accessibilityHidden(true)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(DSColor.separator, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("recap-invite")
    }
}

/// Under the calendar of the history: the month shown there and its year, when they hold enough.
struct RecapButtons: View {
    let month: Date
    let trainedDays: Set<Int>
    @Environment(\.locale) private var locale
    @State private var opened: RecapPeriod?

    private var periods: [RecapPeriod] {
        [RecapPeriod.containing(month, kind: .month), .containing(month, kind: .year)]
            .filter { $0.trainedDays(in: trainedDays) >= $0.minimumDays }
    }

    var body: some View {
        if !periods.isEmpty {
            AdaptiveRow(spacing: Spacing.sm) {
                ForEach(periods) { period in
                    Button { opened = period } label: {
                        HStack(spacing: Spacing.xs) {
                            Image(systemName: "play.fill").font(DSFont.footnote).accessibilityHidden(true)
                            Text("recap.open \(RecapWords.title(period, locale: locale))").font(DSFont.subheadline.weight(.semibold))
                        }
                            .foregroundStyle(DSColor.textPrimary)
                            .lineLimit(1).minimumScaleFactor(0.5)
                            .padding(.horizontal, Spacing.sm)
                            .frame(maxWidth: .infinity, minHeight: HitTarget.minimum)
                            .background(DSColor.surfaceOverlay, in: DSButtonShape())
                            .contentShape(DSButtonShape())
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityIdentifier("recap-open-\(period.kind.rawValue)")
                }
            }
            .fullScreenCover(item: $opened) { RecapStoryView(period: $0) }
        }
    }
}

enum RecapWords {
    static func title(_ period: RecapPeriod, locale: Locale) -> String {
        if period.kind == .year { return period.start.formatted(.dateTime.year().locale(locale)) }
        let isThisYear = Calendar.current.isDate(period.start, equalTo: .now, toGranularity: .year)
        let month = Date.FormatStyle.dateTime.month(.wide).locale(locale)
        return period.start.formatted(isThisYear ? month : month.year()).capitalized(with: locale)
    }
}
