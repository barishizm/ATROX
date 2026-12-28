import DataKit
import DesignSystem
import SwiftUI
import UIKit

/// Start / end frame of an exercise cross-fading in a loop (P031). Tap pauses or resumes; a horizontal swipe flips
/// to the other frame by hand. With Reduce Motion the loop does not run by itself.
struct ExerciseImageCarousel: View {
    let frames: [String]
    var interval: Duration = .milliseconds(1400)
    /// Fills the width up to this height and sinks into black, as the head of a page; nil draws it as a card.
    var heroHeight: CGFloat?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    @State private var paused = false
    @State private var images: [String: UIImage] = [:]

    var body: some View {
        ZStack {
            heroHeight == nil ? DSColor.surfaceRaised : .black
            ForEach(Array(frames.enumerated()), id: \.offset) { offset, name in
                if let image = images[name] {
                    Image(uiImage: image).resizable().aspectRatio(contentMode: heroHeight == nil ? .fit : .fill)
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                        .clipped()
                        .nightGraded()
                        .opacity(offset == index ? 1 : 0)
                }
            }
            if images.isEmpty {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(DSFont.icon(.huge, weight: .regular)).foregroundStyle(DSColor.textTertiary)
            }
        }
        .frame(maxWidth: .infinity)
        .modifier(CarouselFrame(heroHeight: heroHeight))
        .overlay(alignment: heroHeight == nil ? .bottom : .bottomTrailing) { indicator }
        .animation(reduceMotion ? nil : DSMotion.draw, value: index)
        .contentShape(Rectangle())
        .onTapGesture { paused.toggle() }
        .gesture(
            DragGesture(minimumDistance: 24).onEnded { value in
                guard frames.count > 1, abs(value.translation.width) > abs(value.translation.height) else { return }
                paused = true
                Haptics.play(.selection)
                step(by: value.translation.width < 0 ? 1 : -1)
            }
        )
        .task(id: frames) { await loadImages() }
        .task(id: paused) { await loop() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("exercise.image.label")
        .accessibilityValue(Text("exercise.image.frame \(index + 1) \(max(frames.count, 1))"))
        .accessibilityHint(paused ? "exercise.image.hint.resume" : "exercise.image.hint.pause")
        .accessibilityAddTraits(.isImage)
        .accessibilityAction { paused.toggle() }
        .accessibilityAdjustableAction { direction in
            paused = true
            step(by: direction == .increment ? 1 : -1)
        }
        .accessibilityIdentifier("exercise-image")
    }

    private var indicator: some View {
        HStack(spacing: Spacing.sm) {
            if paused, frames.count > 1 { Image(systemName: "pause.fill").font(DSFont.icon(.tiny, weight: .regular)) }
            ForEach(frames.indices, id: \.self) { offset in
                Circle().fill(offset == index ? DSColor.accent : DSColor.textTertiary).frame(width: 6, height: 6)
            }
        }
        .padding(heroHeight == nil ? Spacing.sm : Spacing.md)
        // Above the name, which reaches into the picture.
        .padding(.bottom, heroHeight == nil ? 0 : Spacing.xl)
        .opacity(frames.count > 1 ? 1 : 0)
    }

    private func step(by delta: Int) {
        guard !frames.isEmpty else { return }
        index = (index + delta + frames.count) % frames.count
    }

    private func loop() async {
        guard !paused, !reduceMotion, frames.count > 1 else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: interval)
            if Task.isCancelled { break }
            step(by: 1)
        }
    }

    /// Thumbnail first (usually bundled, instant), then the full-size image.
    private func loadImages() async {
        index = 0
        images = [:]
        for name in frames {
            if let thumb = await ThumbnailLoader.shared.image(named: ImageNaming.thumb(forFull: name)) {
                images[name] = thumb
            }
        }
        for name in frames {
            if let full = await ThumbnailLoader.shared.image(named: name) { images[name] = full }
        }
    }
}

private struct CarouselFrame: ViewModifier {
    let heroHeight: CGFloat?
    @Environment(\.isWide) private var isWide

    func body(content: Content) -> some View {
        if let heroHeight {
            content.frame(height: heroHeight).clipped().overlay {
                LinearGradient(
                    stops: [
                        .init(color: .black.opacity(0.6), location: 0), .init(color: .black.opacity(0.05), location: 0.34),
                        .init(color: .black.opacity(0.1), location: 0.55), .init(color: .black, location: 1),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
                .allowsHitTesting(false)
            }
            .overlay { if isWide { ColumnEdges() } }
        } else {
            content.aspectRatio(4.0 / 3.0, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        }
    }
}
