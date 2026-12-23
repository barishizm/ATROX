import Foundation

/// Sync status shared by every local model (docs/02-MIMARI.md §2.3).
public enum SyncState: String, Sendable, Codable, CaseIterable {
    case synced
    case pending
    case failed
}
