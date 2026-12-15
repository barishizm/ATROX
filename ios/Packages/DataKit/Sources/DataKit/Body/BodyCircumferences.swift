import Foundation

/// Tape measurements taken with a weigh-in, all in centimetres and all optional. `Site` lists them in the order the
/// form shows them (upper body, core, lower body), each with its key path, so forms and checks need no list of their own.
public struct BodyCircumferences: Sendable, Equatable, Hashable {
    public var neckCm: Double?
    public var shoulderCm: Double?
    public var chestCm: Double?
    public var rightArmCm: Double?
    public var leftArmCm: Double?
    public var rightForearmCm: Double?
    public var leftForearmCm: Double?
    public var waistCm: Double?
    public var hipCm: Double?
    public var rightThighCm: Double?
    public var leftThighCm: Double?
    public var rightCalfCm: Double?
    public var leftCalfCm: Double?

    public init() {}

    /// Accepted range for any site; anything outside it is a typing slip.
    public static let validRangeCm = 10.0...250.0

    public var isEmpty: Bool { Site.allCases.allSatisfy { self[keyPath: $0.keyPath] == nil } }

    public subscript(site: Site) -> Double? {
        get { self[keyPath: site.keyPath] }
        set { self[keyPath: site.keyPath] = newValue }
    }

    public enum Region: String, CaseIterable, Sendable {
        case upper, core, lower
    }

    public enum Site: String, CaseIterable, Sendable, Identifiable {
        case neck, shoulder, chest, rightArm, leftArm, rightForearm, leftForearm
        case waist, hip
        case rightThigh, leftThigh, rightCalf, leftCalf

        public var id: String { rawValue }

        public var region: Region {
            switch self {
            case .neck, .shoulder, .chest, .rightArm, .leftArm, .rightForearm, .leftForearm: .upper
            case .waist, .hip: .core
            case .rightThigh, .leftThigh, .rightCalf, .leftCalf: .lower
            }
        }

        public var keyPath: WritableKeyPath<BodyCircumferences, Double?> {
            switch self {
            case .neck: \.neckCm
            case .shoulder: \.shoulderCm
            case .chest: \.chestCm
            case .rightArm: \.rightArmCm
            case .leftArm: \.leftArmCm
            case .rightForearm: \.rightForearmCm
            case .leftForearm: \.leftForearmCm
            case .waist: \.waistCm
            case .hip: \.hipCm
            case .rightThigh: \.rightThighCm
            case .leftThigh: \.leftThighCm
            case .rightCalf: \.rightCalfCm
            case .leftCalf: \.leftCalfCm
            }
        }
    }
}
