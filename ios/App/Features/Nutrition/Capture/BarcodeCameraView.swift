import DataKit
import DesignSystem
import SwiftUI

/// Reads one barcode and hands the product over (food editor).
struct BarcodeCameraView: View {
    let onFound: (PackagedFood) -> Void
    let onClose: () -> Void
    @State private var camera = CameraModel()
    @State private var model: FoodCaptureModel
    @State private var typedCode = ""

    init(service: any PackagedFoodService, onFound: @escaping (PackagedFood) -> Void, onClose: @escaping () -> Void) {
        self.onFound = onFound
        self.onClose = onClose
        _model = State(initialValue: FoodCaptureModel(mode: .barcode, meal: .snack, service: nil, products: service, locale: "en"))
    }

    var body: some View {
        VStack(spacing: Spacing.md) {
            HStack {
                CameraButton(systemImage: "xmark", label: "nutrition.camera.close", action: onClose).accessibilityIdentifier("scan-close")
                Spacer()
                if camera.traits.hasTorch {
                    CameraButton(systemImage: "flashlight.on.fill", label: "nutrition.scan.torch", isOn: camera.torchOn) { camera.toggleTorch() }
                }
            }
            CameraViewfinder(camera: camera).clipShape(RoundedRectangle(cornerRadius: Radius.xl, style: .continuous)).aspectRatio(3 / 4, contentMode: .fit)
            Text(message).font(DSFont.subheadline).foregroundStyle(.white.opacity(0.8)).multilineTextAlignment(.center)
            HStack(spacing: Spacing.sm) {
                TextField("nutrition.barcode.number", text: $typedCode).keyboardType(.numberPad).textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("barcode-number")
                Button("nutrition.barcode.find") { model.type(typedCode) }
                    .buttonStyle(.borderedProminent).buttonBorderShape(.dsButton).tint(DSColor.accentFill)
                    .disabled(ProductCode.normalized(typedCode) == nil).accessibilityIdentifier("barcode-find")
            }
            Spacer(minLength: 0)
        }
        .padding(Spacing.md)
        .background(Color.black.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .task { await camera.run() }
        .onChange(of: camera.state) { _, state in if state == .running { camera.readCodes(true) } }
        .onChange(of: camera.code?.reading) { if let code = camera.code { model.read(code.value) } }
        .onChange(of: model.product) { _, product in if case .found(let food) = product { onFound(food) } }
        .onDisappear {
            camera.stop()
            model.leave()
        }
        .screenIdentifier("scan-barcode")
    }

    private var message: LocalizedStringKey {
        switch model.product {
        case .none, .found: "nutrition.scan.hint"
        case .looking: "nutrition.capture.looking"
        case .missing: "nutrition.barcode.notfound"
        case .mistyped: "nutrition.barcode.mistyped"
        case .failed: "nutrition.barcode.error"
        }
    }
}
