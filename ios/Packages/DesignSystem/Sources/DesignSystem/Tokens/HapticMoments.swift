import SwiftUI

#if os(iOS)
import CoreHaptics
#endif

/// A pattern of its own for the few moments that carry one (docs/DESIGN.md, "Haptics"). Everything else stays with the
/// system's patterns in `Haptics.Kind`, which people already know.
public enum HapticMoment: Sendable, Hashable {
    /// A set is done: the bar comes to rest on the rack.
    case setDone
    /// The set was a record: the knock of the set goes on and climbs.
    case record
    /// Three, two, one before a rest is over, each firmer than the last.
    case restCount(Int)
    /// The rest is over: two firm knocks, felt through a pocket.
    case restOver
    /// XP arrived.
    case xp
    /// A goal of the day is reached, or the streak grew.
    case goal
    /// A rank is reached: a swell, then the burst.
    case rankUp
    /// A number is being worked out on the screen: quicker and quicker until it stands.
    case countUp
    /// The number stands.
    case reveal
    /// Water falls into the glass.
    case water
    /// Something is taken off: a knock that falls away.
    case removed
    /// It is back: the same knock the other way round.
    case restored
}

extension HapticMoment {
    /// One tap of the engine, or with a `length` a hum. Intensity and sharpness run from 0 to 1, times are seconds.
    struct Beat: Equatable, Sendable {
        var time: Double
        var intensity: Double
        var sharpness: Double
        var length: Double = 0
    }

    var beats: [Beat] {
        switch self {
        case .setDone:
            [Beat(time: 0, intensity: 1, sharpness: 0.65), Beat(time: 0.085, intensity: 0.5, sharpness: 0.2)]
        case .record:
            // Starts after the set's own knock, which the tap already gave.
            [
                Beat(time: 0.24, intensity: 0.55, sharpness: 0.4), Beat(time: 0.34, intensity: 0.75, sharpness: 0.6),
                Beat(time: 0.44, intensity: 1, sharpness: 0.85), Beat(time: 0.46, intensity: 0.45, sharpness: 0.3, length: 0.28),
            ]
        case .restCount(let left):
            [Beat(time: 0, intensity: left <= 1 ? 0.8 : left == 2 ? 0.6 : 0.45, sharpness: left <= 1 ? 0.7 : 0.5)]
        case .restOver:
            [
                Beat(time: 0, intensity: 1, sharpness: 0.5), Beat(time: 0.02, intensity: 0.6, sharpness: 0.3, length: 0.12),
                Beat(time: 0.24, intensity: 1, sharpness: 0.8), Beat(time: 0.26, intensity: 0.7, sharpness: 0.4, length: 0.18),
            ]
        case .xp:
            [Beat(time: 0, intensity: 0.45, sharpness: 0.7), Beat(time: 0.08, intensity: 0.65, sharpness: 0.9)]
        case .goal:
            [
                Beat(time: 0, intensity: 0.5, sharpness: 0.4), Beat(time: 0.11, intensity: 0.7, sharpness: 0.6),
                Beat(time: 0.25, intensity: 1, sharpness: 0.75),
            ]
        case .rankUp:
            // The burst falls together with the sparks, 0.8 s after the page opens.
            (0..<8).map { Beat(time: Double($0) * 0.09, intensity: 0.25 + Double($0) * 0.06, sharpness: 0.2 + Double($0) * 0.05) }
                + [Beat(time: 0.8, intensity: 1, sharpness: 0.8), Beat(time: 0.82, intensity: 0.7, sharpness: 0.3, length: 0.35)]
        case .countUp:
            // Fourteen ticks in 1.3 s; the gaps close towards the end.
            (0..<14).map { index in
                let share = Double(index) / 13
                return Beat(time: 1.3 * share.squareRoot(), intensity: 0.2 + 0.35 * share, sharpness: 0.5)
            }
        case .reveal:
            [Beat(time: 0, intensity: 1, sharpness: 0.6), Beat(time: 0.02, intensity: 0.5, sharpness: 0.2, length: 0.3)]
        case .water:
            [
                Beat(time: 0, intensity: 0.6, sharpness: 0.15), Beat(time: 0.12, intensity: 0.45, sharpness: 0.1),
                Beat(time: 0.21, intensity: 0.3, sharpness: 0.05),
            ]
        case .removed:
            [Beat(time: 0, intensity: 0.75, sharpness: 0.55), Beat(time: 0.09, intensity: 0.35, sharpness: 0.1)]
        case .restored:
            [Beat(time: 0, intensity: 0.35, sharpness: 0.1), Beat(time: 0.09, intensity: 0.75, sharpness: 0.55)]
        }
    }

    /// What a device without its own patterns plays; nil where silence is better than a wrong word.
    var fallback: Haptics.Kind? {
        switch self {
        case .setDone, .restOver, .goal, .rankUp, .reveal, .water: .success
        case .restCount, .xp, .restored: .light
        case .removed: .medium
        // The set's knock was already felt.
        case .record, .countUp: nil
        }
    }
}

public extension Haptics {
    /// Device setting (Settings, "Haptics"). Not part of the account: a phone and an iPad are held differently.
    nonisolated static let enabledKey = "settings.haptics"
    nonisolated static func isEnabled(in defaults: UserDefaults = .standard) -> Bool { defaults.object(forKey: enabledKey) as? Bool ?? true }

    static func play(_ moment: HapticMoment) {
        guard isEnabled() else { return }
        #if os(iOS)
        if HapticEngine.play(moment.beats) { return }
        #endif
        if let kind = moment.fallback { play(kind) }
    }
}

#if os(iOS)
/// Plays patterns of our own. The engine sleeps by itself when nothing is played and is made anew when the system took it away.
@MainActor
private enum HapticEngine {
    private static let isSupported = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private static var engine: CHHapticEngine?

    /// False when nothing could be played.
    static func play(_ beats: [HapticMoment.Beat]) -> Bool {
        guard isSupported else { return false }
        do {
            let engine = try running()
            let events = beats.map { beat in
                CHHapticEvent(
                    eventType: beat.length > 0 ? .hapticContinuous : .hapticTransient,
                    parameters: [
                        CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(beat.intensity)),
                        CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(beat.sharpness)),
                    ],
                    relativeTime: beat.time, duration: beat.length
                )
            }
            try engine.makePlayer(with: CHHapticPattern(events: events, parameters: [])).start(atTime: CHHapticTimeImmediate)
            return true
        } catch {
            engine = nil
            return false
        }
    }

    private static func running() throws -> CHHapticEngine {
        let ready: CHHapticEngine
        if let engine { ready = engine } else {
            ready = try CHHapticEngine()
            // Never touches the music that plays during a workout.
            ready.playsHapticsOnly = true
            ready.isAutoShutdownEnabled = true
            // Called on a thread of the system's.
            ready.resetHandler = { @Sendable in Task { @MainActor in engine = nil } }
            engine = ready
        }
        try ready.start()
        return ready
    }
}
#endif

public extension View {
    /// Plays when `trigger` changes. In place of `sensoryFeedback`, which knows nothing of the setting.
    func haptic<Value: Equatable>(
        _ kind: Haptics.Kind, trigger: Value, when isWanted: @escaping (_ old: Value, _ new: Value) -> Bool = { _, _ in true }
    ) -> some View {
        onChange(of: trigger) { old, new in if isWanted(old, new) { Haptics.play(kind) } }
    }
}
