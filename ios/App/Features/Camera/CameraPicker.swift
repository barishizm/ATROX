import DesignSystem
import SwiftUI

/// The camera inside ATROX for one photo: take it, look at it, use it or take another. For the coach and progress photos.
struct CameraPicker: View {
    /// Counts down before the photo, for a phone that stands on its own.
    var offersTimer = false
    let onImage: (UIImage?) -> Void

    @State private var camera = CameraModel()
    @State private var taken: UIImage?
    @State private var failed = false
    @State private var timer = 0
    @State private var countdown: Int?

    static var isAvailable: Bool { CameraModel.isAvailable }

    var body: some View {
        VStack(spacing: Spacing.md) {
            HStack {
                CameraButton(systemImage: "xmark", label: "nutrition.camera.close") { onImage(nil) }.accessibilityIdentifier("camera-close")
                Spacer()
                if taken == nil {
                    if offersTimer {
                        CameraButton(systemImage: timer == 0 ? "timer" : "\(timer).circle.fill", label: "camera.timer", isOn: timer > 0) {
                            timer = timer == 0 ? 3 : timer == 3 ? 10 : 0
                        }
                        .accessibilityValue(Text(verbatim: "\(timer)"))
                    }
                    if camera.traits.hasTorch {
                        CameraButton(systemImage: "flashlight.on.fill", label: "nutrition.scan.torch", isOn: camera.torchOn) { camera.toggleTorch() }
                    }
                }
            }
            picture.clipShape(RoundedRectangle(cornerRadius: Radius.xl, style: .continuous)).aspectRatio(3 / 4, contentMode: .fit)
            if failed { Text("camera.capture.failed").font(DSFont.footnote).foregroundStyle(DSColor.warning) }
            Spacer(minLength: 0)
            if let taken { review(taken) } else { controls }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .task { await camera.run() }
        .onDisappear { camera.stop() }
        .screenIdentifier("camera")
    }

    @ViewBuilder private var picture: some View {
        ZStack(alignment: .bottom) {
            CameraViewfinder(camera: camera)
            if let taken {
                Image(uiImage: taken).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity).background(.black)
                    .accessibilityLabel(Text("camera.taken.a11y"))
            } else {
                CameraZoomBar(camera: camera).padding(.bottom, Spacing.sm)
            }
            if let countdown {
                Text(verbatim: "\(countdown)").dsHero(size: 140, weight: .black).foregroundStyle(.white).shadow(radius: 20)
                    .contentTransition(.numericText(countsDown: true)).frame(maxHeight: .infinity)
            }
        }
    }

    private var controls: some View {
        HStack {
            Color.clear.frame(width: 48, height: 48)
            Spacer()
            CameraShutter(isBusy: camera.isCapturing || countdown != nil, label: "nutrition.camera.shutter") { Task { await take() } }
                .accessibilityIdentifier("camera-shutter")
            Spacer()
            CameraButton(systemImage: "arrow.triangle.2.circlepath.camera", label: "camera.flip") { Task { await camera.flip() } }
                .opacity(camera.traits.canFlip ? 1 : 0).disabled(!camera.traits.canFlip || countdown != nil)
        }
        .disabled(camera.state != .running)
        .opacity(camera.state == .running ? 1 : 0.4)
    }

    private func review(_ image: UIImage) -> some View {
        VStack(spacing: Spacing.sm) {
            PrimaryButton("camera.use", systemImage: "checkmark") { onImage(image) }.accessibilityIdentifier("camera-use")
            SecondaryButton("camera.retake", systemImage: "arrow.counterclockwise") { withMotion(DSMotion.state) { taken = nil } }
                .accessibilityIdentifier("camera-retake")
        }
    }

    private func take() async {
        failed = false
        if timer > 0 {
            for left in stride(from: timer, to: 0, by: -1) {
                withMotion(DSMotion.state) { countdown = left }
                Haptics.play(.selection)
                try? await Task.sleep(for: .seconds(1))
            }
            countdown = nil
        }
        Haptics.play(.medium)
        guard let data = await camera.capture(), let image = await FoodImage.decoded(data, maxDimension: 2400) else {
            failed = true
            Haptics.play(.error)
            return
        }
        withMotion(DSMotion.state) { taken = image }
    }
}
