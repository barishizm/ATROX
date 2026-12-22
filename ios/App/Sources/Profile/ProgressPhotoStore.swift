import Foundation
import UIKit

/// The three poses of a progress photo set, in the order the form shows them.
enum ProgressPose: String, CaseIterable, Identifiable, Sendable {
    case front, side, back
    var id: String { rawValue }
}

/// Progress photos, kept only on this device: one JPEG per pose of a weigh-in, under Application Support with file
/// protection, never synced to ATROX's servers (docs/00-KARARLAR.md §5.5). Files are grouped by user, so a sign-out
/// that removes the user's data removes their photos with it.
struct ProgressPhotoStore: Sendable {
    let root: URL

    static let shared = ProgressPhotoStore(
        root: URL.applicationSupportDirectory.appending(path: "ProgressPhotos", directoryHint: .isDirectory)
    )

    /// Long side of a stored photo, in pixels: sharp on a phone, a few hundred kB as JPEG.
    static let maxPixels: CGFloat = 1600

    func url(userId: UUID, measurementId: UUID, pose: ProgressPose) -> URL {
        folder(userId).appending(path: "\(measurementId.uuidString)-\(pose.rawValue).jpg")
    }

    func save(_ image: UIImage, userId: UUID, measurementId: UUID, pose: ProgressPose) throws {
        try FileManager.default.createDirectory(at: folder(userId), withIntermediateDirectories: true)
        guard let data = Self.scaled(image).jpegData(compressionQuality: 0.8) else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url(userId: userId, measurementId: measurementId, pose: pose), options: [.atomic, .completeFileProtection])
    }

    func image(userId: UUID, measurementId: UUID, pose: ProgressPose) -> UIImage? {
        UIImage(contentsOfFile: url(userId: userId, measurementId: measurementId, pose: pose).path(percentEncoded: false))
    }

    /// Which poses each weigh-in has a photo for.
    func index(userId: UUID) -> [UUID: Set<ProgressPose>] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder(userId).path(percentEncoded: false))) ?? []
        var result: [UUID: Set<ProgressPose>] = [:]
        for name in names where name.hasSuffix(".jpg") {
            let stem = name.dropLast(4)
            guard let dash = stem.lastIndex(of: "-"),
                  let id = UUID(uuidString: String(stem[..<dash])),
                  let pose = ProgressPose(rawValue: String(stem[stem.index(after: dash)...])) else { continue }
            result[id, default: []].insert(pose)
        }
        return result
    }

    func delete(userId: UUID, measurementId: UUID) {
        for pose in ProgressPose.allCases {
            try? FileManager.default.removeItem(at: url(userId: userId, measurementId: measurementId, pose: pose))
        }
    }

    /// The photos follow the weigh-ins to another owner (a guest who gets an account).
    func move(from old: UUID, to new: UUID) throws {
        let files = FileManager.default
        let source = folder(old), target = folder(new)
        guard files.fileExists(atPath: source.path(percentEncoded: false)) else { return }
        try files.createDirectory(at: target, withIntermediateDirectories: true)
        for file in try files.contentsOfDirectory(at: source, includingPropertiesForKeys: nil) {
            let place = target.appending(path: file.lastPathComponent)
            if !files.fileExists(atPath: place.path(percentEncoded: false)) { try files.moveItem(at: file, to: place) }
        }
        try? files.removeItem(at: source)
    }

    func deleteAll(userId: UUID) { try? FileManager.default.removeItem(at: folder(userId)) }

    /// Every user's photos on this device (sign-out).
    func deleteAll() {
        try? FileManager.default.removeItem(at: root)
    }

    private func folder(_ userId: UUID) -> URL {
        root.appending(path: userId.uuidString, directoryHint: .isDirectory)
    }

    private static func scaled(_ image: UIImage) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxPixels, longest > 0 else { return image }
        let factor = maxPixels / longest
        let target = CGSize(width: (size.width * factor).rounded(), height: (size.height * factor).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: target)) }
    }
}
