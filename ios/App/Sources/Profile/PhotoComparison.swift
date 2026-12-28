import DataKit
import Foundation

/// Which progress photos can stand against each other: every pose taken on two days or more.
struct PhotoComparison: Equatable {
    /// One photo of a pose: its weigh-in.
    struct Shot: Identifiable, Hashable {
        let id: UUID
        let date: Date
        let weightKg: Double
    }

    /// Two photos of one pose; `before` is always the older one.
    struct Pair: Equatable {
        var before: Shot
        var after: Shot

        var weightChangeKg: Double { after.weightKg - before.weightKg }
    }

    /// Oldest first, only the poses with something to compare.
    let shots: [ProgressPose: [Shot]]

    init(measurements: [MeasurementSnapshot], index: [UUID: Set<ProgressPose>]) {
        let ordered = measurements.sorted { ($0.input.date, $0.createdAt) < ($1.input.date, $1.createdAt) }
        var found: [ProgressPose: [Shot]] = [:]
        for measurement in ordered {
            for pose in index[measurement.id] ?? [] {
                found[pose, default: []].append(Shot(id: measurement.id, date: measurement.input.date, weightKg: measurement.input.weightKg))
            }
        }
        shots = found.filter { $0.value.count > 1 }
    }

    var poses: [ProgressPose] { ProgressPose.allCases.filter { shots[$0] != nil } }
    var isPossible: Bool { !shots.isEmpty }

    /// The first photo against the latest one.
    func opening(_ pose: ProgressPose) -> Pair? {
        guard let all = shots[pose], let first = all.first, let last = all.last, all.count > 1 else { return nil }
        return Pair(before: first, after: last)
    }

    /// What may stand on the left of `pair.after`: everything older.
    func earlier(than shot: Shot, _ pose: ProgressPose) -> [Shot] {
        let all = shots[pose] ?? []
        return Array(all.prefix { $0.id != shot.id })
    }

    /// What may stand on the right of `pair.before`: everything newer.
    func later(than shot: Shot, _ pose: ProgressPose) -> [Shot] {
        Array((shots[pose] ?? []).drop { $0.id != shot.id }.dropFirst())
    }

    /// Another pose keeps the two days when it has both of them, otherwise it opens on its own first and latest.
    func pair(_ pose: ProgressPose, keeping pair: Pair?) -> Pair? {
        if let pair, let all = shots[pose], all.contains(pair.before), all.contains(pair.after) { return pair }
        return opening(pose)
    }
}
