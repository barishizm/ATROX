import DesignSystem
import ImageIO
import PhotosUI
import SwiftUI

/// The geometry of the square crop: the photo is first scaled so its short side fills the square, `zoom` enlarges it
/// from there, and `offset` slides it, never far enough to show an empty edge. Kept free of views so it is testable.
struct AvatarCropState: Equatable {
    /// The photo's size in pixels.
    let imageSize: CGSize
    /// The crop square's side on screen, in points.
    let side: CGFloat
    private(set) var zoom: CGFloat = 1
    private(set) var offset: CGSize = .zero

    static let maxZoom: CGFloat = 5
    static let outputSide: CGFloat = 512

    init(imageSize: CGSize, side: CGFloat) {
        self.imageSize = imageSize
        self.side = side
    }

    /// Points per photo pixel at zoom 1.
    private var baseScale: CGFloat { side / max(1, min(imageSize.width, imageSize.height)) }
    var displaySize: CGSize { CGSize(width: imageSize.width * baseScale * zoom, height: imageSize.height * baseScale * zoom) }

    mutating func setZoom(_ value: CGFloat) {
        zoom = min(max(value, 1), Self.maxZoom)
        offset = clamped(offset)
    }

    mutating func setOffset(_ value: CGSize) { offset = clamped(value) }

    private func clamped(_ value: CGSize) -> CGSize {
        let limitX = max(0, (displaySize.width - side) / 2)
        let limitY = max(0, (displaySize.height - side) / 2)
        return CGSize(width: min(max(value.width, -limitX), limitX), height: min(max(value.height, -limitY), limitY))
    }

    /// The visible square as a JPEG of `outputSide` pixels.
    func jpeg(from image: UIImage) -> Data? {
        let out = Self.outputSide
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let k = out / side
        let size = CGSize(width: displaySize.width * k, height: displaySize.height * k)
        let origin = CGPoint(x: out / 2 - size.width / 2 + offset.width * k, y: out / 2 - size.height / 2 + offset.height * k)
        return UIGraphicsImageRenderer(size: CGSize(width: out, height: out), format: format).jpegData(withCompressionQuality: 0.85) { _ in
            image.draw(in: CGRect(origin: origin, size: size))
        }
    }

    /// Decodes picked photo data at a working size (orientation applied), so a 48 MP photo never sits in memory whole.
    static func decode(_ data: Data, maxPixel: Int = 2048) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }
}

/// Pan and zoom a picked photo under a circular window; "Use" returns the square JPEG that will be uploaded.
struct AvatarCropView: View {
    let image: UIImage
    let onDone: (Data, UIImage) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var state: AvatarCropState
    @State private var dragStart: CGSize?
    @State private var zoomStart: CGFloat?

    init(image: UIImage, onDone: @escaping (Data, UIImage) -> Void) {
        self.image = image
        self.onDone = onDone
        _state = State(initialValue: AvatarCropState(imageSize: image.size, side: Self.side))
    }

    private static let side: CGFloat = 320

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.lg) {
                Spacer(minLength: 0)
                cropArea(side: Self.side)
                VStack(spacing: Spacing.xs) {
                    Slider(value: Binding(get: { state.zoom }, set: { state.setZoom($0) }), in: 1...AvatarCropState.maxZoom)
                        .accessibilityLabel(Text("social.avatar.zoom"))
                    Text("social.avatar.crop.hint").font(DSFont.footnote).foregroundStyle(DSColor.textSecondary)
                }
                .frame(width: Self.side)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DSColor.background)
            .navigationTitle("social.avatar.crop.title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("social.cancel") { dismiss() } }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .confirmationAction) {
                    Button("social.avatar.use") {
                        if let data = state.jpeg(from: image), let preview = UIImage(data: data) {
                            onDone(data, preview)
                            dismiss()
                        }
                    }
                    .accessibilityIdentifier("avatar-use")
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
    }

    private func move(_ width: CGFloat, _ height: CGFloat) {
        state.setOffset(CGSize(width: state.offset.width + width, height: state.offset.height + height))
    }

    private func cropArea(side: CGFloat) -> some View {
        ZStack {
            Image(uiImage: image).resizable()
                .frame(width: state.displaySize.width, height: state.displaySize.height)
                .offset(state.offset)
        }
        .frame(width: side, height: side)
        .clipped()
        // Everything outside the circle is dimmed, so what stays bright is exactly what becomes the picture.
        .overlay {
            Canvas { context, size in
                var path = Path(CGRect(origin: .zero, size: size))
                path.addEllipse(in: CGRect(origin: .zero, size: size))
                context.fill(path, with: .color(.black.opacity(0.6)), style: FillStyle(eoFill: true))
            }
            .allowsHitTesting(false)
        }
        .overlay { Circle().strokeBorder(.white.opacity(0.85), lineWidth: 1.5).allowsHitTesting(false) }
        .contentShape(Rectangle())
        .gesture(
            DragGesture()
                .onChanged { value in
                    let start = dragStart ?? state.offset
                    dragStart = start
                    state.setOffset(CGSize(width: start.width + value.translation.width, height: start.height + value.translation.height))
                }
                .onEnded { _ in dragStart = nil }
        )
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { value in
                    let start = zoomStart ?? state.zoom
                    zoomStart = start
                    state.setZoom(start * value.magnification)
                }
                .onEnded { _ in zoomStart = nil }
        )
        .accessibilityElement()
        .accessibilityLabel(Text("social.avatar.crop.title"))
        .accessibilityAdjustableAction { direction in
            state.setZoom(state.zoom + (direction == .increment ? 0.5 : -0.5))
        }
        .accessibilityAction(named: "social.avatar.move.up") { move(0, -24) }
        .accessibilityAction(named: "social.avatar.move.down") { move(0, 24) }
        .accessibilityAction(named: "social.avatar.move.left") { move(-24, 0) }
        .accessibilityAction(named: "social.avatar.move.right") { move(24, 0) }
    }
}
