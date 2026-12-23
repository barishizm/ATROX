import AVFoundation
import DesignSystem
import Observation
import UIKit

/// The state of a camera on screen.
@MainActor @Observable
final class CameraModel {
    enum State: Equatable { case starting, running, interrupted, denied, failed }

    private(set) var state: State = .starting
    private(set) var traits = CameraEngine.Traits()
    private(set) var isCapturing = false
    private(set) var torchOn = false
    private(set) var isFront = false
    private(set) var zoom: Double = 1
    /// The last product number that came into view; the count makes the same one readable again.
    private(set) var code: (value: String, reading: Int)?

    @ObservationIgnored let engine = CameraEngine()
    @ObservationIgnored private var startedAt: Double = 1
    @ObservationIgnored private var scripted: Task<Void, Never>?
    /// Between `start` and `stop`. What the engine reports outside of it is about a camera nobody looks through.
    @ObservationIgnored private var isWanted = false

    static var isAvailable: Bool { ScriptedCamera.isOn || CameraEngine.isAvailable }

    /// Asks the first time.
    static func hasAccess() async -> Bool {
        guard !ScriptedCamera.isOn else { return true }
        guard AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined else {
            return AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        }
        return await AVCaptureDevice.requestAccess(for: .video)
    }

    /// Runs the camera until the surrounding task ends.
    func run() async {
        guard await Self.hasAccess() else { state = .denied; return }
        // The page may be gone by the time the question is answered.
        guard !Task.isCancelled else { return }
        guard !ScriptedCamera.isOn else { return await start() }
        let events = engine.listen()
        await start()
        for await event in events { handle(event) }
    }

    func handle(_ event: CameraEngine.Event) {
        guard isWanted else { return }
        switch event {
        case .interrupted(let isInterrupted):
            if isInterrupted { torchOn = false }
            state = isInterrupted ? .interrupted : .running
        case .failed: state = .failed
        case .code(let value): code = (value, (code?.reading ?? 0) + 1)
        }
    }

    func start() async {
        // Without permission there is nothing to start, and the page keeps showing the way to the settings.
        guard state != .denied else { return }
        isWanted = true
        guard !ScriptedCamera.isOn else {
            traits = .init(hasTorch: true, canFlip: true, zooms: [0.5, 1, 2], maxZoom: 6)
            state = .running
            return
        }
        let started = await engine.start(isFront ? .front : .back)
        // Stopped meanwhile: the next start says how it went.
        guard isWanted else { return }
        guard let started else { state = .failed; return }
        traits = started.traits
        state = started.isRunning ? .running : .interrupted
    }

    func stop() {
        isWanted = false
        torchOn = false
        // Until it runs again there is no photo to take.
        if state == .running || state == .interrupted { state = .starting }
        engine.stop()
    }

    /// The photo as the camera wrote it; nil when it could not take one.
    func capture() async -> Data? {
        guard !isCapturing, state == .running else { return nil }
        isCapturing = true
        defer { isCapturing = false }
        if ScriptedCamera.isOn { return ScriptedCamera.photo }
        return await engine.capture()
    }

    func flip() async {
        guard traits.canFlip, !isCapturing else { return }
        isFront.toggle()
        torchOn = false
        zoom = 1
        await start()
    }

    func toggleTorch() {
        torchOn.toggle()
        engine.setTorch(torchOn)
    }

    func setZoom(_ value: Double, smoothly: Bool = true) {
        zoom = min(max(value, traits.zooms.first ?? 1), traits.maxZoom)
        engine.setZoom(zoom, smoothly: smoothly)
    }

    func pinch(_ scale: Double, began: Bool) {
        if began { startedAt = zoom }
        setZoom(startedAt * scale, smoothly: false)
    }

    /// Reads product numbers, or stops doing so.
    func readCodes(_ on: Bool) {
        code = nil
        engine.readCodes(on)
        scripted?.cancel()
        guard on, ScriptedCamera.isOn else { return }
        scripted = Task {
            try? await Task.sleep(for: ScriptedCamera.codeDelay)
            if !Task.isCancelled { code = (ScriptedCamera.code, 1) }
        }
    }
}

/// `-uitest-fake-camera`: a still picture instead of a camera, for the Simulator and the UI tests.
enum ScriptedCamera {
    static let code = "4006381333931"
    #if DEBUG
    static let isOn = ProcessInfo.processInfo.arguments.contains("-uitest-fake-camera")
    /// How long the package lies there before it is read; longer where a test needs time to type.
    static let codeDelay: Duration = ProcessInfo.processInfo.arguments.contains("-uitest-slow-code") ? .seconds(8) : .seconds(1.2)
    static var photo: Data? { UIImage(named: "MealLunchPhoto")?.jpegData(compressionQuality: 0.9) }
    #else
    static let isOn = false
    static let codeDelay: Duration = .zero
    static var photo: Data? { nil }
    #endif
}
