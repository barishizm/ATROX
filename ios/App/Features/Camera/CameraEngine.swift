import AVFoundation
import UIKit

/// Owns the capture session. Everything about the session happens on one serial queue; what the screen has to know comes
/// out of `listen`.
final class CameraEngine: NSObject, @unchecked Sendable {
    enum Event: Sendable, Equatable {
        /// Another app, a call or Split View holds the camera, or gave it back.
        case interrupted(Bool)
        case failed
        /// A product number, read twice in a row and with a correct check digit.
        case code(String)
    }

    /// What the running camera can do.
    struct Traits: Sendable, Equatable {
        var hasTorch = false
        var canFlip = false
        /// Zoom steps as people know them ("0.5×", "1×", "2×").
        var zooms: [Double] = [1]
        var maxZoom: Double = 1
    }

    /// `isRunning` is false while something else holds the camera; it comes on by itself when that is over.
    struct Started: Sendable, Equatable { var traits: Traits; var isRunning: Bool }

    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let codeOutput = AVCaptureMetadataOutput()
    private let queue = DispatchQueue(label: "atrox.camera", qos: .userInitiated)

    // Only touched on `queue`.
    private var listener: AsyncStream<Event>.Continuation?
    private var device: AVCaptureDevice?
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var shot: (id: UUID, reply: CheckedContinuation<Data?, Never>)?
    private var wantsToRun = false
    private var readsCodes = false
    private var steady = SteadyCode()
    private var restarts = 0

    override init() {
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(wasInterrupted), name: AVCaptureSession.wasInterruptedNotification, object: session)
        center.addObserver(self, selector: #selector(interruptionEnded), name: AVCaptureSession.interruptionEndedNotification, object: session)
        center.addObserver(self, selector: #selector(runtimeError), name: AVCaptureSession.runtimeErrorNotification, object: session)
        center.addObserver(self, selector: #selector(sceneChanged), name: AVCaptureDevice.subjectAreaDidChangeNotification, object: nil)
    }

    deinit { listener?.finish() }

    /// What happens from now on. One listener at a time; the one before ends.
    func listen() -> AsyncStream<Event> {
        let (events, continuation) = AsyncStream.makeStream(of: Event.self, bufferingPolicy: .bufferingNewest(8))
        queue.async {
            self.listener?.finish()
            self.listener = continuation
        }
        return events
    }

    private func report(_ event: Event) { queue.async { self.listener?.yield(event) } }

    // MARK: Running

    /// Puts the session together without switching the camera on, while its page is still on the way: starting is then all
    /// that is left to do.
    func prepare(_ position: AVCaptureDevice.Position) {
        queue.async { if self.device == nil { _ = self.configure(position) } }
    }

    /// Nil when there is no usable camera at `position`.
    func start(_ position: AVCaptureDevice.Position) async -> Started? {
        await withCheckedContinuation { reply in
            queue.async {
                self.wantsToRun = true
                guard self.device?.position == position || self.configure(position) else {
                    reply.resume(returning: nil)
                    return
                }
                if !self.session.isRunning { self.session.startRunning() }
                reply.resume(returning: Started(traits: self.traits(), isRunning: self.isDelivering))
            }
        }
    }

    func stop() {
        queue.async {
            self.wantsToRun = false
            self.answer(nil)
            // Also while a call holds it: the system would switch it on again afterwards.
            self.session.stopRunning()
        }
    }

    private var isDelivering: Bool { session.isRunning && !session.isInterrupted }

    private func configure(_ position: AVCaptureDevice.Position) -> Bool {
        guard let next = Self.device(position), let input = try? AVCaptureDeviceInput(device: next) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        let old = session.inputs
        old.forEach(session.removeInput)
        guard session.canAddInput(input) else {
            old.forEach { if session.canAddInput($0) { session.addInput($0) } }
            return false
        }
        session.addInput(input)
        if !session.outputs.contains(photoOutput) {
            guard session.canAddOutput(photoOutput) else { return false }
            session.addOutput(photoOutput)
            photoOutput.maxPhotoQualityPrioritization = .balanced
        }
        if !session.outputs.contains(codeOutput), session.canAddOutput(codeOutput) {
            session.addOutput(codeOutput)
            codeOutput.setMetadataObjectsDelegate(self, queue: queue)
        }
        let codes: [AVMetadataObject.ObjectType] = [.ean13, .ean8, .upce, .itf14]
        codeOutput.metadataObjectTypes = codes.filter(codeOutput.availableMetadataObjectTypes.contains)
        device = next
        rotation = AVCaptureDevice.RotationCoordinator(device: next, previewLayer: nil)
        // A camera of several lenses starts on its widest one; people expect 1×.
        setZoom(1)
        focus(at: CGPoint(x: 0.5, y: 0.5), locks: false)
        return true
    }

    /// The camera made of all lenses comes first: it changes to the close-up lens by itself when a plate or a barcode is
    /// too near for the main one.
    private static func device(_ position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        let types: [AVCaptureDevice.DeviceType] = position == .front
            ? [.builtInTrueDepthCamera, .builtInWideAngleCamera]
            : [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
        let found = AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: position).devices
        return types.lazy.compactMap { type in found.first { $0.deviceType == type } }.first
    }

    /// Asking for the lenses takes a while the first time, so the answer is kept; `warmUp` asks before anyone waits for it.
    static let isAvailable = device(.back) != nil
    private static let hasFront = device(.front) != nil

    @concurrent static func warmUp() async { _ = (isAvailable, hasFront) }

    private func traits() -> Traits {
        guard let device else { return Traits() }
        let shown = device.displayVideoZoomFactorMultiplier
        let widest = device.minAvailableVideoZoomFactor * shown
        let longest = min(device.maxAvailableVideoZoomFactor * shown, 6)
        return Traits(
            hasTorch: device.hasTorch, canFlip: device.position == .back ? Self.hasFront : Self.isAvailable,
            zooms: [0.5, 1, 2].filter { $0 >= widest - 0.01 && $0 <= longest }, maxZoom: longest
        )
    }

    // MARK: Controls

    /// `zoom` as shown to people; the device counts from its widest lens.
    func setZoom(_ zoom: Double, smoothly: Bool = false) {
        change { device in
            let factor = min(
                max(zoom / device.displayVideoZoomFactorMultiplier, device.minAvailableVideoZoomFactor), device.maxAvailableVideoZoomFactor
            )
            if smoothly { device.ramp(toVideoZoomFactor: factor, withRate: 8) } else { device.videoZoomFactor = factor }
        }
    }

    func setTorch(_ on: Bool) {
        change { device in
            guard device.hasTorch, device.isTorchAvailable, device.isTorchModeSupported(on ? .on : .off) else { return }
            device.torchMode = on ? .on : .off
        }
    }

    /// `point` in the camera's own coordinates (0…1). A touched point is kept until the scene changes.
    func focus(at point: CGPoint, locks: Bool = true) {
        change { device in
            device.isSubjectAreaChangeMonitoringEnabled = locks
            if device.isFocusPointOfInterestSupported {
                device.focusPointOfInterest = point
                let mode: AVCaptureDevice.FocusMode = locks ? .autoFocus : .continuousAutoFocus
                if device.isFocusModeSupported(mode) { device.focusMode = mode }
            }
            if device.isExposurePointOfInterestSupported {
                device.exposurePointOfInterest = point
                if device.isExposureModeSupported(.continuousAutoExposure) { device.exposureMode = .continuousAutoExposure }
            }
        }
    }

    /// The phone was moved to something else: the touched point means nothing any more.
    @objc private func sceneChanged(_ note: Notification) {
        nonisolated(unsafe) let changed = note.object as? AVCaptureDevice
        queue.async { if let device = self.device, changed === device { self.focus(at: CGPoint(x: 0.5, y: 0.5), locks: false) } }
    }

    func readCodes(_ on: Bool) {
        queue.async {
            self.readsCodes = on
            self.steady = SteadyCode()
        }
    }

    private func change(_ body: @escaping @Sendable (AVCaptureDevice) -> Void) {
        queue.async {
            guard let device = self.device, (try? device.lockForConfiguration()) != nil else { return }
            body(device)
            device.unlockForConfiguration()
        }
    }

    // MARK: Taking a photo

    /// Nil when the camera could not take one. Always answers: a lost photo must not leave the shutter dead.
    func capture() async -> Data? {
        await withCheckedContinuation { reply in
            queue.async {
                // Without a live connection `capturePhoto` raises instead of failing.
                guard self.shot == nil, self.session.isRunning, let connection = self.photoOutput.connection(with: .video),
                      connection.isActive, connection.isEnabled else {
                    reply.resume(returning: nil)
                    return
                }
                let id = UUID()
                self.shot = (id, reply)
                if let angle = self.rotation?.videoRotationAngleForHorizonLevelCapture, connection.isVideoRotationAngleSupported(angle) {
                    connection.videoRotationAngle = angle
                }
                // A selfie is kept the way the preview showed it.
                if connection.isVideoMirroringSupported {
                    connection.automaticallyAdjustsVideoMirroring = false
                    connection.isVideoMirrored = self.device?.position == .front
                }
                let settings = AVCapturePhotoSettings()
                settings.photoQualityPrioritization = .balanced
                self.photoOutput.capturePhoto(with: settings, delegate: self)
                self.queue.asyncAfter(deadline: .now() + 6) { if self.shot?.id == id { self.answer(nil) } }
            }
        }
    }

    private func answer(_ data: Data?) {
        shot?.reply.resume(returning: data)
        shot = nil
    }

    // MARK: Interruptions

    @objc private func wasInterrupted() {
        queue.async { self.answer(nil) }
        report(.interrupted(true))
    }

    @objc private func interruptionEnded() {
        queue.async {
            guard self.wantsToRun else { return }
            if !self.session.isRunning { self.session.startRunning() }
            // The notification itself says that it is over; `isInterrupted` may still say otherwise at this moment.
            self.report(self.session.isRunning ? .interrupted(false) : .failed)
        }
    }

    @objc private func runtimeError() {
        queue.async {
            self.answer(nil)
            guard self.wantsToRun else { return }
            // The system's media service restarts now and then; starting again is enough. Not for ever, though.
            self.restarts += 1
            if self.restarts <= 3 { self.session.startRunning() }
            self.report(self.session.isRunning ? .interrupted(self.session.isInterrupted) : .failed)
        }
    }
}

extension CameraEngine: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        queue.async { self.answer(data) }
    }
}

extension CameraEngine: AVCaptureMetadataOutputObjectsDelegate {
    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard readsCodes else { return }
        let middle = CGPoint(x: 0.5, y: 0.5)
        // Two packages in the picture: the one that is aimed at.
        let aimed = objects.compactMap { $0 as? AVMetadataMachineReadableCodeObject }.min {
            hypot($0.bounds.midX - middle.x, $0.bounds.midY - middle.y) < hypot($1.bounds.midX - middle.x, $1.bounds.midY - middle.y)
        }
        guard let code = steady.read(aimed?.stringValue, isShort: aimed?.type == .upce) else { return }
        report(.code(code))
    }
}

/// Lets a code through once it was read twice in a row, and not again before another one or a pause came between.
struct SteadyCode {
    private var last: String?
    private var count = 0

    mutating func read(_ value: String?, isShort: Bool = false) -> String? {
        guard let value, let code = ProductCode.normalized(value, isShort: isShort) else { return nil }
        if code == last { count += 1 } else { (last, count) = (code, 1) }
        return count == 2 ? code : nil
    }
}

/// The number under a product's bars.
enum ProductCode {
    /// Digits with a correct check digit; nil for a misread or something that is no product number.
    /// `isShort`: read from the narrow UPC-E bars of small American packages, which stand for a number of 12 digits.
    static func normalized(_ text: String, isShort: Bool = false) -> String? {
        let digits = text.filter { !$0.isWhitespace }
        if isShort { return expanded(digits) ?? checked(digits) }
        return checked(digits) ?? expanded(digits)
    }

    private static func checked(_ digits: String) -> String? {
        guard [8, 12, 13, 14].contains(digits.count), digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        let numbers = digits.compactMap(\.wholeNumberValue)
        let sum = numbers.dropLast().reversed().enumerated().reduce(0) { $0 + $1.element * ($1.offset.isMultiple(of: 2) ? 3 : 1) }
        return (10 - sum % 10) % 10 == numbers.last ? digits : nil
    }
    /// UPC-E leaves out the zeros of a UPC-A; its sixth digit says where they were.
    private static func expanded(_ digits: String) -> String? {
        guard digits.count == 8, digits.allSatisfy({ $0.isASCII && $0.isNumber }), digits.hasPrefix("0") || digits.hasPrefix("1") else { return nil }
        let d = Array(digits)
        let body: String = switch d[6] {
        case "0", "1", "2": String(d[1...2]) + String(d[6]) + "0000" + String(d[3...5])
        case "3": String(d[1...3]) + "00000" + String(d[4...5])
        case "4": String(d[1...4]) + "00000" + String(d[5])
        default: String(d[1...5]) + "0000" + String(d[6])
        }
        return checked(String(d[0]) + body + String(d[7]))
    }
}
