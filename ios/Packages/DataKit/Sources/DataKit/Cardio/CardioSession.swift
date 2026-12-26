import Foundation

/// What was done. The raw value is stored (`diary_logs.label`), so it never changes.
public enum CardioKind: String, Sendable, Codable, CaseIterable, Identifiable {
    case walk, run, bike, elliptical, row, stairs, rope, swim, other
    public var id: String { rawValue }

    /// Kinds whose distance is something people know afterwards.
    public var hasDistance: Bool {
        switch self {
        case .walk, .run, .bike, .elliptical, .row, .swim: true
        case .stairs, .rope, .other: false
        }
    }
}

public enum CardioEffort: String, Sendable, Codable, CaseIterable, Identifiable {
    case light, moderate, hard
    public var id: String { rawValue }
}

/// One cardio session as it is entered. Stored as a diary log of the kind `activity`, which has synced since schema 29:
/// `label` = kind, `quantity` = minutes, `amount` = estimated kcal (0 = unknown), `text` = the rest as JSON.
public struct CardioInput: Sendable, Equatable {
    public static let minutesRange = 1...240
    public static let maxDistanceMeters = 500_000.0

    public var kind: CardioKind
    public var startedAt: Date
    public var minutes: Int
    public var effort: CardioEffort
    public var distanceMeters: Double?
    /// The workout it was added to on the summary.
    public var workoutId: UUID?
    /// The free text of a row an early version wrote; those show as `.other` under their own name.
    public var name: String?

    public init(
        kind: CardioKind, startedAt: Date, minutes: Int, effort: CardioEffort = .moderate, distanceMeters: Double? = nil,
        workoutId: UUID? = nil, name: String? = nil
    ) {
        self.kind = kind
        self.startedAt = startedAt
        self.minutes = minutes
        self.effort = effort
        self.distanceMeters = distanceMeters
        self.workoutId = workoutId
        self.name = name
    }

    private struct Details: Codable {
        var effort: String?
        var distanceM: Double?
        var workoutId: UUID?
    }

    public var isValid: Bool {
        Self.minutesRange.contains(minutes) && (distanceMeters.map { $0 > 0 && $0 <= Self.maxDistanceMeters } ?? true)
    }

    /// - Parameter fallbackKcal: kept when nothing can be estimated (a row with a number of its own).
    public func log(weightKg: Double?, fallbackKcal: Double = 0) -> DiaryLogInput {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let details = Details(effort: effort.rawValue, distanceM: kind.hasDistance ? distanceMeters : nil, workoutId: workoutId)
        let text = (try? encoder.encode(details)).flatMap { String(bytes: $0, encoding: .utf8) } ?? ""
        return DiaryLogInput(
            kind: .activity, at: startedAt, endedAt: startedAt.addingTimeInterval(Double(minutes) * 60),
            amount: CardioMath.kcal(kind: kind, effort: effort, minutes: minutes, weightKg: weightKg) ?? fallbackKcal,
            quantity: Double(minutes), label: kind == .other ? name ?? kind.rawValue : kind.rawValue, text: text
        )
    }

    /// nil for every other kind of diary log.
    public init?(log: DiaryLogInput) {
        guard log.kind == .activity else { return nil }
        let known = CardioKind(rawValue: log.label)
        let details = try? JSONDecoder().decode(Details.self, from: Data(log.text.utf8))
        self.init(
            kind: known ?? .other, startedAt: log.at,
            minutes: min(max(Int(log.quantity.rounded()), Self.minutesRange.lowerBound), Self.minutesRange.upperBound),
            effort: details?.effort.flatMap(CardioEffort.init) ?? .moderate, distanceMeters: details?.distanceM,
            workoutId: details?.workoutId, name: known == nil ? log.label : nil
        )
    }
}

public struct CardioSession: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let updatedAt: Date
    public let input: CardioInput
    /// Estimated active energy; nil when it is not known.
    public let kcal: Int?

    public init?(_ snapshot: DiaryLogSnapshot) {
        guard let input = CardioInput(log: snapshot.input) else { return nil }
        id = snapshot.id
        updatedAt = snapshot.updatedAt
        self.input = input
        kcal = snapshot.input.amount > 0 ? Int(snapshot.input.amount.rounded()) : nil
    }
}

public enum CardioMath {
    /// WHO 2020: 150 to 300 moderate minutes a week for adults; a vigorous minute counts as two.
    public static let weeklyGoalMinutes = 150

    /// MET values of the 2024 Adult Compendium of Physical Activities (code in brackets). Where it has no lighter or harder
    /// entry, the nearest one stands. nil for `.other`: nothing is known about it.
    public static func met(_ kind: CardioKind, _ effort: CardioEffort) -> Double? {
        let values: (light: Double, moderate: Double, hard: Double)
        switch kind {
        case .walk: values = (3.0, 3.8, 4.8)         // 17170, 17190, 17200
        case .run: values = (6.5, 8.5, 10.5)         // 12028, 12030, 12060
        case .bike: values = (4.0, 5.8, 8.0)         // 01214, 01218, 01228
        case .elliptical: values = (5.0, 5.0, 9.0)   // 02048, 02048, 02049
        case .row: values = (5.0, 5.0, 7.3)          // 02071, 02071, 02070
        case .stairs: values = (4.5, 6.8, 9.3)       // 17133, 17131, 17134
        case .rope: values = (9.0, 11.0, 11.0)       // 02069, 02068, 02068
        case .swim: values = (5.8, 8.0, 10.5)        // 18240, 18290, 18280
        case .other: return nil
        }
        return switch effort {
        case .light: values.light
        case .moderate: values.moderate
        case .hard: values.hard
        }
    }

    /// Active energy (without what the body burns at rest, as Apple Health counts it).
    public static func kcal(kind: CardioKind, effort: CardioEffort, minutes: Int, weightKg: Double?) -> Double? {
        guard let weightKg, weightKg > 0, let met = met(kind, effort) else { return nil }
        return ((met - 1) * weightKg * Double(minutes) / 60).rounded()
    }

    /// Vigorous from 6 MET on, as WHO defines it.
    public static func isVigorous(_ input: CardioInput) -> Bool {
        met(input.kind, input.effort).map { $0 >= 6 } ?? (input.effort == .hard)
    }

    /// Minutes toward the weekly goal.
    public static func goalMinutes(_ inputs: [CardioInput]) -> Int {
        inputs.reduce(0) { $0 + $1.minutes * (isVigorous($1) ? 2 : 1) }
    }
}
