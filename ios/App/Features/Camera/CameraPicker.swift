import DesignSystem
import PhotosUI
import SwiftUI

/// The camera inside ATROX for one photo: take it or pick it from the library, look at it, use it or take another. For the coach and progress photos.
struct CameraPicker: View {
    /// Counts down before the photo, for a phone that stands on its own.
    var offersTimer = false
    let onImage: (UIImage?) -> Void

    @State private var camera = CameraModel()
    @State private var taken: UIImage?
    @State private var failed = false
    @State private var timer = 0
    @State private var countdown: Int?
    @State private var shot: Task<Void, Never>?
    @State private var libraryItem: PhotosPickerItem?
    @State private var loadsLibrary = false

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
            if loadsLibrary { ProgressView("nutrition.photo.loading").foregroundStyle(.white).font(DSFont.footnote) }
            if failed { Text("camera.capture.failed").font(DSFont.footnote).foregroundStyle(DSColor.warning) }
            Spacer(minLength: 0)
            if let taken { review(taken) } else { controls }
        }
        .padding(Spacing.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .task { await camera.run() }
        .onChange(of: libraryItem) { _, item in load(item) }
        .onDisappear {
            shot?.cancel()
            camera.stop()
        }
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
            // Works without the camera too: when it is not allowed or somebody is calling.
            PhotosPicker(selection: $libraryItem, matching: .images, preferredItemEncoding: .compatible) {
                Image(systemName: "photo.on.rectangle").font(.title3.weight(.semibold)).foregroundStyle(.white)
                    .frame(width: 48, height: 48).background(DSColor.surfaceRaised, in: DSButtonShape())
            }
            .buttonStyle(PressScaleStyle()).disabled(isBusy)
            .accessibilityLabel(Text("nutrition.add.library")).accessibilityIdentifier("camera-library")
            Spacer()
            CameraShutter(isBusy: isBusy, label: "nutrition.camera.shutter") { shot = Task { await take() } }
                .disabled(camera.state != .running).opacity(camera.state == .running ? 1 : 0.4)
                .accessibilityIdentifier("camera-shutter")
            Spacer()
            CameraButton(systemImage: "arrow.triangle.2.circlepath.camera", label: "camera.flip") { Task { await camera.flip() } }
                .opacity(!camera.traits.canFlip ? 0 : camera.state == .running ? 1 : 0.4)
                .disabled(!camera.traits.canFlip || isBusy || camera.state != .running)
        }
    }

    private var isBusy: Bool { camera.isCapturing || countdown != nil || loadsLibrary }

    private func load(_ item: PhotosPickerItem?) {
        guard let item else { return }
        libraryItem = nil
        failed = false
        loadsLibrary = true
        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            await show(data)
            loadsLibrary = false
        }
    }

    private func show(_ data: Data?) async {
        guard let data, let image = await FoodImage.decoded(data, maxDimension: 2400) else {
            failed = true
            Haptics.play(.error)
            return
        }
        withMotion(DSMotion.state) { taken = image }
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
                // Closed while it counted.
                guard !Task.isCancelled else { return countdown = nil }
            }
            countdown = nil
        }
        Haptics.play(.medium)
        await show(await camera.capture())
    }
}
