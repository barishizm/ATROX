import AVFoundation
import DesignSystem
import SwiftUI

/// The live picture in the shape of the photo: what is inside the frame is what is taken. Touch focuses, two fingers zoom.
struct CameraViewfinder: View {
    let camera: CameraModel
    @State private var focus: FocusMark?
    @State private var isPinching = false

    private struct FocusMark: Equatable { let id = UUID(); let point: CGPoint }

    var body: some View {
        ZStack {
            Color.black
            if ScriptedCamera.isOn {
                GeometryReader { proxy in
                    Image("MealLunchPhoto").resizable().scaledToFill().frame(width: proxy.size.width, height: proxy.size.height).clipped()
                }
                .accessibilityHidden(true)
            } else if camera.state != .denied, camera.state != .failed {
                CameraPreview(view: camera.preview, isRunning: camera.state == .running, starts: camera.starts) { point, inCamera in
                    camera.engine.focus(at: inCamera)
                    focus = FocusMark(point: point)
                    Haptics.play(.light)
                }
                .gesture(
                    MagnifyGesture()
                        .onChanged { value in
                            camera.pinch(value.magnification, began: !isPinching)
                            isPinching = true
                        }
                        .onEnded { _ in isPinching = false }
                )
                .accessibilityElement()
                .accessibilityLabel(Text("camera.preview.a11y"))
            }
            if let focus { FocusSquare().id(focus.id).position(focus.point).allowsHitTesting(false).transition(.opacity) }
            overlay
        }
        .task(id: focus) {
            guard focus != nil else { return }
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { withMotion(DSMotion.state) { focus = nil } }
        }
    }

    @ViewBuilder private var overlay: some View {
        switch camera.state {
        case .starting: ProgressView().foregroundStyle(.white)
        case .running: EmptyView()
        case .interrupted:
            message("pause.circle", title: "camera.interrupted.title", text: "camera.interrupted.message")
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(.black.opacity(0.7))
        case .denied: message("camera.fill", title: "nutrition.camera.denied.title", text: "camera.denied.message", opensSettings: true)
        case .failed: message("camera.fill", title: "nutrition.camera.failed.title", text: "nutrition.camera.failed.message")
        }
    }

    private func message(_ icon: String, title: LocalizedStringKey, text: LocalizedStringKey, opensSettings: Bool = false) -> some View {
        VStack(spacing: Spacing.md) {
            Image(systemName: icon).font(DSFont.icon(.huge, weight: .regular)).foregroundStyle(.white.opacity(0.7)).accessibilityHidden(true)
            Text(title).font(DSFont.headline).foregroundStyle(.white)
            Text(text).font(DSFont.subheadline).foregroundStyle(.white.opacity(0.75))
            if opensSettings, let url = URL(string: UIApplication.openSettingsURLString) {
                Link("nutrition.camera.settings", destination: url).font(DSFont.headline).foregroundStyle(DSColor.accent)
                    .frame(minHeight: HitTarget.minimum)
            }
        }
        .multilineTextAlignment(.center)
        .padding(Spacing.lg)
    }
}

private struct FocusSquare: View {
    @State private var isSet = false

    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(DSColor.accent, lineWidth: 2)
            .frame(width: 76, height: 76).scaleEffect(isSet ? 1 : 1.35)
            .onAppear { withMotion(DSMotion.state) { isSet = true } }
            .accessibilityHidden(true)
    }
}

/// "0.5×  1×  2×" on the lower edge of the picture; the chosen one shows the exact zoom.
struct CameraZoomBar: View {
    let camera: CameraModel
    @Environment(\.locale) private var locale

    var body: some View {
        if camera.traits.zooms.count > 1 {
            HStack(spacing: Spacing.xs) {
                ForEach(camera.traits.zooms, id: \.self) { step in
                    let isOn = step == camera.traits.zooms.last { $0 <= camera.zoom + 0.01 }
                    Button {
                        Haptics.play(.selection)
                        camera.setZoom(step)
                    } label: {
                        Text(verbatim: "\((isOn ? camera.zoom : step).formatted(.number.precision(.fractionLength(0...1)).locale(locale)))×")
                            .font(DSFont.numericSmall)
                            .frame(minWidth: HitTarget.minimum, minHeight: 36)
                            .dsGlassChip(isOn: isOn, lifts: false)
                            .frame(minHeight: HitTarget.minimum).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .dsAnimation(DSMotion.state, value: camera.zoom)
        }
    }
}

/// A round button over the camera picture.
struct CameraButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    var isOn = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage).font(DSFont.icon(.large))
            .contentTransition(.symbolEffect(.replace))
            .frame(width: 48, height: 48).dsGlassChip(isOn: isOn, in: Circle())
            }
            .buttonStyle(.plain)
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The label of the button that opens the photo library, beside the shutter.
struct PhotoLibraryGlyph: View {
    var body: some View {
        Image(systemName: "photo.on.rectangle").font(DSFont.icon(.large))
            .frame(width: 48, height: 48).dsGlassChip(isOn: false, in: Circle())
    }
}

struct CameraShutter: View {
    let isBusy: Bool
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(.white, lineWidth: 4).frame(width: 82, height: 82)
                Circle().fill(.white).frame(width: 66, height: 66).scaleEffect(isBusy ? 0.82 : 1)
            }
            .dsAnimation(DSMotion.press, value: isBusy)
        }
        .buttonStyle(PressScaleStyle())
        .disabled(isBusy)
        .accessibilityLabel(Text(label))
    }
}

private struct CameraPreview: UIViewRepresentable {
    let view: CameraPreviewView
    let isRunning: Bool
    /// `CameraModel.starts`: another lens may be behind the picture after each start.
    let starts: Int
    let onFocus: (_ shown: CGPoint, _ inCamera: CGPoint) -> Void

    /// Holds the camera's one picture. When SwiftUI builds this place anew the picture moves over instead of being made again.
    final class Holder: UIView {
        override func layoutSubviews() {
            super.layoutSubviews()
            subviews.first?.frame = bounds
        }
    }

    func makeUIView(context: Context) -> Holder {
        let holder = Holder()
        holder.addSubview(view)
        return holder
    }

    func updateUIView(_ holder: Holder, context: Context) {
        view.onTap = isRunning ? onFocus : nil
        if isRunning { view.follow() }
    }
}

/// The picture of a capture session.
final class CameraPreviewView: UIView {
    override static var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    private var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }  // swiftlint:disable:this force_cast
    var onTap: ((CGPoint, CGPoint) -> Void)?
    private var coordinator: AVCaptureDevice.RotationCoordinator?
    private var angle: NSKeyValueObservation?

    /// `session` must not run yet, see `CameraModel.preview`.
    init(session: AVCaptureSession) {
        super.init(frame: .zero)
        previewLayer.session = session
        previewLayer.videoGravity = .resizeAspectFill
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }

    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        guard let onTap else { return }
        let point = gesture.location(in: self)
        onTap(point, previewLayer.captureDevicePointConverted(fromLayerPoint: point))
    }

    /// Keeps the picture upright on a folding phone and an iPad too, where "up" is not the long side.
    func follow() {
        guard let device = (previewLayer.connection?.inputPorts.first?.input as? AVCaptureDeviceInput)?.device,
              coordinator?.device !== device else { return }
        let next = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
        coordinator = next
        turn(next.videoRotationAngleForHorizonLevelPreview)
        angle = next.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { [weak self] _, change in
            guard let angle = change.newValue else { return }
            Task { @MainActor in self?.turn(angle) }
        }
    }

    private func turn(_ angle: CGFloat) {
        guard let connection = previewLayer.connection, connection.videoRotationAngle != angle,
              connection.isVideoRotationAngleSupported(angle) else { return }
        connection.videoRotationAngle = angle
    }
}
