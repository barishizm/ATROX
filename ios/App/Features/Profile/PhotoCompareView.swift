import DataKit
import DesignSystem
import SwiftUI

/// Two progress photos of one pose on top of each other, with a line to drag between then and now.
/// The photos are read from this phone and go nowhere (`ProgressPhotoStore`).
struct PhotoCompareView: View {
    let comparison: PhotoComparison
    let weightUnit: WeightUnit
    let url: (UUID, ProgressPose) -> URL

    @State private var pose: ProgressPose
    @State private var pair: PhotoComparison.Pair?
    /// Where the line stands, 0 … 1 from the left: on its left the older photo, on its right the newer one.
    @State private var split = 1.0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    init(comparison: PhotoComparison, weightUnit: WeightUnit, url: @escaping (UUID, ProgressPose) -> URL) {
        self.comparison = comparison
        self.weightUnit = weightUnit
        self.url = url
        let first = comparison.poses.first ?? .front
        _pose = State(initialValue: first)
        _pair = State(initialValue: comparison.opening(first))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.md) {
                if comparison.poses.count > 1 {
                    CapsulePicker(items: comparison.poses, selection: $pose, title: \.titleKey) { "compare-pose-\($0.rawValue)" }
                }
                if let pair {
                    PhotoSplit(before: url(pair.before.id, pose), after: url(pair.after.id, pose), split: $split)
                    days(pair)
                }
            }
            .padding(.horizontal, Spacing.md).padding(.bottom, Spacing.md)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DSColor.background.ignoresSafeArea())
            .navigationTitle("compare.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                DSToolbarItem(placement: .cancellationAction) {
                    Button("common.close", systemImage: "xmark") { dismiss() }.accessibilityIdentifier("compare-close")
                }
            }
        }
        .onChange(of: pose) { _, new in pair = comparison.pair(new, keeping: pair) }
        .task {
            // The line comes in from the edge once, which shows that it moves.
            try? await Task.sleep(for: .milliseconds(350))
            withMotion(DSMotion.draw) { split = 0.5 }
        }
        .screenIdentifier("photo-compare")
    }

    private func days(_ pair: PhotoComparison.Pair) -> some View {
        HStack(alignment: .top, spacing: Spacing.sm) {
            day("compare.before", shot: pair.before, choices: comparison.earlier(than: pair.after, pose), id: "before") { self.pair?.before = $0 }
            Text(verbatim: change(pair)).font(DSFont.headline).monospacedDigit().foregroundStyle(DSColor.textPrimary)
                .contentTransition(.numericText())
                .lineLimit(1).fixedSize()
                .padding(.top, Spacing.md)
                .accessibilityIdentifier("compare-change")
            day("compare.after", shot: pair.after, choices: comparison.later(than: pair.before, pose), id: "after") { self.pair?.after = $0 }
        }
        // Beside each other at every size: stacked, they left the photos a third of the page.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .dsAnimation(DSMotion.state, value: pair)
    }

    /// The day of one side. With other days to choose from it is a menu.
    @ViewBuilder
    private func day(
        _ title: LocalizedStringKey, shot: PhotoComparison.Shot, choices: [PhotoComparison.Shot], id: String,
        choose: @escaping (PhotoComparison.Shot) -> Void
    ) -> some View {
        let trailing = id == "after"
        let label = VStack(alignment: trailing ? .trailing : .leading, spacing: Spacing.xxs) {
            HStack(spacing: Spacing.xs) {
                Text(title)
                if choices.count > 1 { Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true) }
            }
            .font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
            Text(shot.date, format: .dateTime.day().month(.abbreviated).year().locale(locale))
                .font(DSFont.subheadline.weight(.semibold)).foregroundStyle(DSColor.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(verbatim: weight(shot.weightKg)).font(DSFont.footnote).monospacedDigit().foregroundStyle(DSColor.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: HitTarget.minimum, alignment: trailing ? .trailing : .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        if choices.count > 1 {
            Menu {
                Picker(title, selection: Binding(get: { shot }, set: { Haptics.play(.selection); choose($0) })) {
                    ForEach(choices) { choice in
                        Text(choice.date, format: .dateTime.day().month(.wide).year().locale(locale)).tag(choice)
                    }
                }
            } label: { label }
                .buttonStyle(.plain)
                .accessibilityIdentifier("compare-\(id)")
        } else {
            label.accessibilityIdentifier("compare-\(id)")
        }
    }

    private func weight(_ kg: Double) -> String {
        let value = weightUnit.value(fromKilograms: kg).formatted(.number.precision(.fractionLength(0...1)).locale(locale))
        return "\(value) \(weightUnit.symbol)"
    }

    private func change(_ pair: PhotoComparison.Pair) -> String {
        let value = weightUnit.value(fromKilograms: pair.after.weightKg) - weightUnit.value(fromKilograms: pair.before.weightKg)
        let text = value.formatted(.number.precision(.fractionLength(0...1)).sign(strategy: .always(includingZero: false)).locale(locale))
        return "\(text) \(weightUnit.symbol)"
    }
}

/// The two photos and the line between them. The finger may start anywhere on the picture.
private struct PhotoSplit: View {
    let before: URL
    let after: URL
    @Binding var split: Double
    @State private var images: (before: UIImage?, after: UIImage?) = (nil, nil)
    @State private var isLoaded = false
    @State private var half = 0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        GeometryReader { proxy in
            let line = proxy.size.width * split
            ZStack(alignment: .leading) {
                photo(images.after, size: proxy.size)
                photo(images.before, size: proxy.size)
                    .mask(alignment: .leading) { Rectangle().frame(width: max(line, 0)) }
                if images.before != nil, images.after != nil { handle.position(x: line, y: proxy.size.height / 2) }
                if isLoaded, images.before == nil || images.after == nil {
                    Text("compare.missing").font(DSFont.subheadline).foregroundStyle(DSColor.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0).onChanged { value in
                    guard proxy.size.width > 0 else { return }
                    let place = min(max(value.location.x / proxy.size.width, 0), 1)
                    // A tap far away moves the line there; under a moving finger it follows at once.
                    if value.translation == .zero { withMotion(DSMotion.state) { split = place } } else { split = place }
                    tick(place)
                }
            )
        }
        .background(DSColor.surfaceOverlay)
        .clipShape(shape)
        .overlay(shape.strokeBorder(DSColor.separator, lineWidth: 1))
        .task(id: [before, after]) {
            let paths = [before, after].map { $0.path(percentEncoded: false) }
            let loaded = await Task.detached(priority: .userInitiated) {
                paths.map { UIImage(contentsOfFile: $0)?.preparingForDisplay() }
            }.value
            images = (loaded[0], loaded[1])
            isLoaded = true
        }
        .accessibilityElement()
        .accessibilityLabel("compare.slider")
        .accessibilityValue(Text(split, format: .percent.precision(.fractionLength(0))))
        .accessibilityAdjustableAction { direction in
            split = min(max(split + (direction == .increment ? 0.1 : -0.1), 0), 1)
        }
        .accessibilityIdentifier("compare-split")
    }

    private var handle: some View {
        ZStack {
            Rectangle().fill(.white).frame(width: 2).frame(maxHeight: .infinity)
            Image(systemName: "arrow.left.and.right").font(DSFont.footnote.weight(.bold)).foregroundStyle(.black)
                .frame(width: HitTarget.minimum, height: HitTarget.minimum)
                .background(.white, in: Circle())
        }
        .accessibilityHidden(true)
    }

    private func photo(_ image: UIImage?, size: CGSize) -> some View {
        Color.clear.frame(width: size.width, height: size.height)
            .overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } }
            .clipped()
    }

    /// Felt in the middle and at both ends, not all the way.
    private func tick(_ place: Double) {
        let now = place <= 0 ? -2 : place >= 1 ? 2 : place < 0.5 ? -1 : 1
        if half != 0, now != half { Haptics.play(.selection) }
        half = now
    }
}

extension ProgressPose {
    var titleKey: LocalizedStringKey { .dynamic("measurements.pose.\(rawValue)") }
}
