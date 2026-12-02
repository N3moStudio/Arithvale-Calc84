import Foundation

public struct BackupProgress: Equatable, Sendable {
    public enum Stage: Int, Sendable {
        case copyingSnapshot, checkingItems, preparingArchive, writingArchive, checkingArchive, savingCopy, checkingSavedCopy
    }

    public let stage: Stage
    public let completed: Int64
    public let total: Int64

    public init(stage: Stage, completed: Int64, total: Int64) {
        self.stage = stage
        self.total = max(0, total)
        self.completed = min(max(0, completed), self.total)
    }

    public var fraction: Double? {
        total > 0 ? Double(completed) / Double(total) : nil
    }
}
