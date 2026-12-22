import AppIntents
import Foundation

/// A button press on the Live Activity, forwarded to the app.
enum WorkoutCommand: Sendable, Equatable {
    /// Log the set that was on screen as shown.
    case completeSet(UUID)
    case skip
    case adjust(seconds: Int)
}

/// Bridge between the Live Activity intents and the running workout. The app installs `handler` at launch; a
/// `LiveActivityIntent` runs in the app's process, so the handler is there when the button is tapped.
@MainActor
final class WorkoutCommandCenter {
    static let shared = WorkoutCommandCenter()

    var handler: (@MainActor (WorkoutCommand) async -> Void)?

    func send(_ command: WorkoutCommand) async {
        await handler?(command)
    }
}

/// "Set done" button. Carries the set it was drawn for, so a second tap or an outdated Lock Screen changes nothing.
struct CompleteSetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "liveactivity.intent.complete"
    static let isDiscoverable = false

    @Parameter(title: "liveactivity.intent.complete") var setId: String

    init() {}
    init(setId: UUID) { self.setId = setId.uuidString }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: setId) { await WorkoutCommandCenter.shared.send(.completeSet(id)) }
        return .result()
    }
}

/// "Skip rest" button.
struct SkipRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "liveactivity.intent.skip"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await WorkoutCommandCenter.shared.send(.skip)
        return .result()
    }
}

/// "+15 s" button.
struct ExtendRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "liveactivity.intent.extend"
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult {
        await WorkoutCommandCenter.shared.send(.adjust(seconds: 15))
        return .result()
    }
}
