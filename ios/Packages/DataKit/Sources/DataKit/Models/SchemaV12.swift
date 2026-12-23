import Foundation
import SwiftData

/// Training plan answers: `UserProfile` gains the muscles to focus on and the training weekdays (V11 → V12 is a
/// lightweight migration). The V1 `UserProfile` class stays frozen in `UserProfile.swift`; every other model is shared
/// with V11.
public enum SchemaV12: VersionedSchema {
    public static let versionIdentifier = Schema.Version(12, 0, 0)

    public static var models: [any PersistentModel.Type] {
        SchemaV11.models.filter { ObjectIdentifier($0) != ObjectIdentifier(SchemaV1.UserProfile.self) } + [UserProfile.self]
    }
}

public typealias UserProfile = SchemaV12.UserProfile

extension SchemaV12 {
    /// One row per user (V12: adds `focusMuscles` and `trainingDays`). Mirrors `public.profiles`.
    @Model
    public final class UserProfile: SyncableRecord {
        @Attribute(.unique) public var id: UUID
        public var userId: UUID
        public var createdAt: Date
        public var updatedAt: Date
        public var deletedAt: Date?
        public var syncStateRaw: String

        public var firstName: String?
        public var lastName: String?
        public var birthDate: Date
        public var sexRaw: String
        public var heightCm: Double
        public var unitSystemRaw: String
        public var experienceRaw: String
        public var goalRaw: String
        public var weeklyFrequency: Int
        public var equipmentAccessRaw: String
        public var limitations: [String]
        public var locale: String
        /// Muscles to train more, as catalog names (`Muscle` raw values), in the order picked. Empty = balanced.
        public var focusMuscles: [String] = []
        /// The weekdays the person trains on, `Calendar` numbers (1 = Sunday … 7 = Saturday). Empty = never asked.
        public var trainingDays: [Int] = []

        public var sex: Sex {
            get { Sex(rawValue: sexRaw) ?? .unspecified }
            set { sexRaw = newValue.rawValue }
        }
        public var unitSystem: UnitSystem {
            get { UnitSystem(rawValue: unitSystemRaw) ?? .metric }
            set { unitSystemRaw = newValue.rawValue }
        }
        public var experience: Experience {
            get { Experience(rawValue: experienceRaw) ?? .noExperience }
            set { experienceRaw = newValue.rawValue }
        }
        public var goal: Goal {
            get { Goal(rawValue: goalRaw) ?? .generalHealth }
            set { goalRaw = newValue.rawValue }
        }
        public var equipmentAccess: EquipmentAccess {
            get { EquipmentAccess(rawValue: equipmentAccessRaw) ?? .fullGym }
            set { equipmentAccessRaw = newValue.rawValue }
        }

        public init(id: UUID = UUID(), userId: UUID, input: ProfileInput, now: Date = Date()) {
            self.id = id
            self.userId = userId
            self.createdAt = now
            self.updatedAt = now
            self.deletedAt = nil
            self.syncStateRaw = SyncState.pending.rawValue
            self.firstName = input.firstName
            self.lastName = input.lastName
            self.birthDate = input.birthDate
            self.sexRaw = input.sex.rawValue
            self.heightCm = input.heightCm
            self.unitSystemRaw = input.unitSystem.rawValue
            self.experienceRaw = input.experience.rawValue
            self.goalRaw = input.goal.rawValue
            self.weeklyFrequency = input.weeklyFrequency
            self.equipmentAccessRaw = input.equipmentAccess.rawValue
            self.limitations = input.limitations
            self.locale = input.locale
            self.focusMuscles = input.focusMuscles
            self.trainingDays = input.trainingDays
        }

        func apply(_ input: ProfileInput) {
            firstName = input.firstName
            lastName = input.lastName
            birthDate = input.birthDate
            sex = input.sex
            heightCm = input.heightCm
            unitSystem = input.unitSystem
            experience = input.experience
            goal = input.goal
            weeklyFrequency = input.weeklyFrequency
            equipmentAccess = input.equipmentAccess
            limitations = input.limitations
            locale = input.locale
            focusMuscles = input.focusMuscles
            trainingDays = input.trainingDays
        }
    }
}
