#if DEBUG
import DataKit
import UIKit

/// Drawn stand-ins for progress photos, so the comparison can be seen without anybody's picture.
enum DebugPhotos {
    /// One per pose for the demo's weigh-ins. Only ever asked for by the in-memory demo account.
    @MainActor
    static func save(for measurements: [MeasurementSnapshot], in store: ProgressPhotoStore) {
        for (place, measurement) in measurements.enumerated() {
            for pose in ProgressPose.allCases {
                try? store.save(draw(pose, hue: place == 0 ? 0.58 : 0.07, width: place == 0 ? 0.62 : 0.74), userId: measurement.userId,
                                measurementId: measurement.id, pose: pose)
            }
        }
    }

    /// Three weigh-ins in a folder of their own.
    @MainActor static var comparison: PhotoCompareView {
        let store = ProgressPhotoStore(root: URL.temporaryDirectory.appending(path: "DebugPhotos"))
        let user = UUID()
        let made = [(0, 61.0), (30, 62.5), (90, 65.0)].map { days, weight in
            MeasurementSnapshot(userId: user, input: MeasurementInput(date: Date(timeIntervalSinceNow: Double(-days) * 86_400), weightKg: weight))
        }
        save(for: made, in: store)
        return PhotoCompareView(
            comparison: PhotoComparison(measurements: made, index: store.index(userId: user)), weightUnit: .kilograms
        ) { store.url(userId: user, measurementId: $0, pose: $1) }
    }

    /// The demo account's own weigh-ins get photos, and the Analysis tab reads them.
    @MainActor
    static func fill(_ container: AppContainer) async {
        guard ProcessInfo.processInfo.arguments.contains("-uitest-demo-history") else { return }
        for _ in 0..<40 where container.analysisProfileModel == nil { try? await Task.sleep(for: .milliseconds(250)) }
        guard let model = container.analysisProfileModel else { return }
        save(for: model.measurements, in: model.photos)
        await model.load()
    }

    private static let symbols: [ProgressPose: String] = [.front: "figure.stand", .side: "figure.walk", .back: "figure.arms.open"]

    private static func draw(_ pose: ProgressPose, hue: CGFloat, width: CGFloat) -> UIImage {
        let size = CGSize(width: 900, height: 1200)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(hue: hue, saturation: 0.35, brightness: 0.35, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            let figure = UIImage(systemName: symbols[pose] ?? "figure.stand")?.withTintColor(UIColor(white: 0.85, alpha: 1), renderingMode: .alwaysOriginal)
            figure?.draw(in: CGRect(x: size.width * (1 - width) / 2, y: 150, width: size.width * width, height: 900))
        }
    }
}
#endif
