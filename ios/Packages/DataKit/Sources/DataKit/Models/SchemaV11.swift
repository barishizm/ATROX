import Foundation
import SwiftData

/// Body measurements: `BodyMeasurement` gains thirteen optional tape measurements in cm (V10 → V11 is a lightweight
/// migration). The V1 `BodyMeasurement` class stays frozen in `BodyMeasurement.swift`; every other model is shared with V10.
public enum SchemaV11: VersionedSchema {
    public static let versionIdentifier = Schema.Version(11, 0, 0)

    public static var models: [any PersistentModel.Type] {
        SchemaV10.models.filter { ObjectIdentifier($0) != ObjectIdentifier(SchemaV1.BodyMeasurement.self) } + [BodyMeasurement.self]
    }
}

public typealias BodyMeasurement = SchemaV11.BodyMeasurement

extension SchemaV11 {
    /// Weight, optional body fat and optional tape measurements on a given day. Mirrors `public.body_measurements`.
    @Model
    public final class BodyMeasurement: SyncableRecord {
        @Attribute(.unique) public var id: UUID
        public var userId: UUID
        public var createdAt: Date
        public var updatedAt: Date
        public var deletedAt: Date?
        public var syncStateRaw: String

        public var date: Date
        public var weightKg: Double
        public var bodyFatPct: Double?
        public var sourceRaw: String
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

        public var source: MeasurementSource {
            get { MeasurementSource(rawValue: sourceRaw) ?? .manual }
            set { sourceRaw = newValue.rawValue }
        }

        public var circumferences: BodyCircumferences {
            var value = BodyCircumferences()
            value.neckCm = neckCm
            value.shoulderCm = shoulderCm
            value.chestCm = chestCm
            value.rightArmCm = rightArmCm
            value.leftArmCm = leftArmCm
            value.rightForearmCm = rightForearmCm
            value.leftForearmCm = leftForearmCm
            value.waistCm = waistCm
            value.hipCm = hipCm
            value.rightThighCm = rightThighCm
            value.leftThighCm = leftThighCm
            value.rightCalfCm = rightCalfCm
            value.leftCalfCm = leftCalfCm
            return value
        }

        public init(id: UUID = UUID(), userId: UUID, input: MeasurementInput, now: Date = Date()) {
            self.id = id
            self.userId = userId
            createdAt = now
            updatedAt = now
            deletedAt = nil
            syncStateRaw = SyncState.pending.rawValue
            date = input.date
            weightKg = input.weightKg
            bodyFatPct = input.bodyFatPct
            sourceRaw = input.source.rawValue
            neckCm = input.circumferences.neckCm
            shoulderCm = input.circumferences.shoulderCm
            chestCm = input.circumferences.chestCm
            rightArmCm = input.circumferences.rightArmCm
            leftArmCm = input.circumferences.leftArmCm
            rightForearmCm = input.circumferences.rightForearmCm
            leftForearmCm = input.circumferences.leftForearmCm
            waistCm = input.circumferences.waistCm
            hipCm = input.circumferences.hipCm
            rightThighCm = input.circumferences.rightThighCm
            leftThighCm = input.circumferences.leftThighCm
            rightCalfCm = input.circumferences.rightCalfCm
            leftCalfCm = input.circumferences.leftCalfCm
        }

        func apply(_ input: MeasurementInput) {
            date = input.date
            weightKg = input.weightKg
            bodyFatPct = input.bodyFatPct
            source = input.source
            neckCm = input.circumferences.neckCm
            shoulderCm = input.circumferences.shoulderCm
            chestCm = input.circumferences.chestCm
            rightArmCm = input.circumferences.rightArmCm
            leftArmCm = input.circumferences.leftArmCm
            rightForearmCm = input.circumferences.rightForearmCm
            leftForearmCm = input.circumferences.leftForearmCm
            waistCm = input.circumferences.waistCm
            hipCm = input.circumferences.hipCm
            rightThighCm = input.circumferences.rightThighCm
            leftThighCm = input.circumferences.leftThighCm
            rightCalfCm = input.circumferences.rightCalfCm
            leftCalfCm = input.circumferences.leftCalfCm
        }
    }
}
