import Foundation
import Synchronization

/// The previews of photos the user sent to the coach, kept on this device only (the server stores a marker, never the
/// photo). Keyed by the message id, so they survive the conversation cache being trimmed or refreshed from the server.
/// Cleared with the conversations: deleting a thread, deleting all, or signing out.
public protocol CoachPhotoStore: Sendable {
    func save(_ photos: [Data], messageId: UUID)
    func photos(messageId: UUID) -> [Data]
    func delete(messageIds: [UUID])
    func clear()
}

/// One folder; `<message id>-<n>.jpg` per photo. Excluded from backups, like the conversation cache's neighbours.
public struct FileCoachPhotoStore: CoachPhotoStore {
    private let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public func save(_ photos: [Data], messageId: UUID) {
        guard !photos.isEmpty else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (index, data) in photos.enumerated() {
            try? data.write(to: file(messageId, index), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    public func photos(messageId: UUID) -> [Data] {
        var result: [Data] = []
        for index in 0..<8 {
            guard let data = try? Data(contentsOf: file(messageId, index)) else { break }
            result.append(data)
        }
        return result
    }

    public func delete(messageIds: [UUID]) {
        for id in messageIds {
            for index in 0..<8 { try? FileManager.default.removeItem(at: file(id, index)) }
        }
    }

    public func clear() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func file(_ messageId: UUID, _ index: Int) -> URL {
        directory.appendingPathComponent("\(messageId.uuidString.lowercased())-\(index).jpg")
    }
}

public final class InMemoryCoachPhotoStore: CoachPhotoStore {
    private let stored = Mutex<[UUID: [Data]]>([:])

    public init() {}

    public func save(_ photos: [Data], messageId: UUID) {
        guard !photos.isEmpty else { return }
        stored.withLock { $0[messageId] = photos }
    }

    public func photos(messageId: UUID) -> [Data] { stored.withLock { $0[messageId] ?? [] } }
    public func delete(messageIds: [UUID]) { stored.withLock { for id in messageIds { $0[id] = nil } } }
    public func clear() { stored.withLock { $0 = [:] } }
}
