import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// Read-only authority for one explicitly requested export. It has no library
/// mutation or unlock API. The worker releases this value (including its key)
/// before offering the completed, encrypted archive to the UI.
public struct VaultBackupExport: Sendable {
    public let libraryID: UUID
    private let header: VaultHeader
    private let key: SymmetricKey
    private let index: Data
    private let items: [VaultItem]
    private let resources: [UUID: URL]

    init(header: VaultHeader, key: SymmetricKey, index: Data, items: [VaultItem], resources: [UUID: URL]) {
        libraryID = header.id
        self.header = header; self.key = key; self.index = index
        self.items = items; self.resources = resources
    }

    /// Copy encrypted resources into an operation-owned snapshot before checking
    /// and assembling it. Source removal or damage fails closed; originals are
    /// never changed. Callers retain their mutation gate through this operation.
    public func write(to destination: URL, progress: @Sendable (BackupProgress) -> Void = { _ in }) throws {
        try Task.checkCancellation()
        let fm = FileManager.default
        let stage = destination.deletingLastPathComponent().appendingPathComponent("snapshot-" + UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: stage, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: stage) }
        let total = try resources.values.reduce(Int64(0)) {
            let size = Int64(try $1.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
            let (sum, overflow) = $0.addingReportingOverflow(size)
            guard size >= 0, !overflow, sum <= Int64(VaultLimits.backupBytes) else { throw VaultError.limit }
            return sum
        }
        var copied: Int64 = 0
        var snapshot: [UUID: URL] = [:]
        progress(.init(stage: .copyingSnapshot, completed: 0, total: total))
        for item in items {
            try Task.checkCancellation()
            guard let source = resources[item.id] else { throw VaultError.invalidBackup }
            let target = stage.appendingPathComponent(item.id.uuidString)
            try Self.copyCiphertext(source, to: target) { count in
                progress(.init(stage: .copyingSnapshot, completed: copied + count, total: total))
            }
            copied += Int64(try target.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
            snapshot[item.id] = target
        }
        for (offset, item) in items.enumerated() {
            try Task.checkCancellation()
            try VaultRepository.authenticateResource(item, at: snapshot[item.id]!, key: key, header: header)
            progress(.init(stage: .checkingItems, completed: Int64(offset + 1), total: Int64(items.count)))
        }
        let prepared = try ArithenBackupArchive.prepare(header: JSONEncoder().encode(header), index: index,
            resources: snapshot, orderedIDs: items.map(\.id), key: key, progress: progress)
        try ArithenBackupArchive.write(prepared, sources: snapshot, to: destination, progress: progress)
    }

    private static func copyCiphertext(_ source: URL, to destination: URL, progress: (Int64) -> Void) throws {
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let output = try ArithenBackupArchive.createExclusive(destination)
        defer { try? output.close() }
        var copied: Int64 = 0
        var ended = false
        var lastReport = ProcessInfo.processInfo.systemUptime
        while !ended {
            try Task.checkCancellation()
            try VaultStream.withChunkPool {
                guard let chunk = try input.read(upToCount: VaultLimits.chunkBytes), !chunk.isEmpty else { ended = true; return }
                copied += Int64(chunk.count)
                guard copied <= Int64(VaultLimits.backupBytes) else { throw VaultError.limit }
                try output.write(contentsOf: chunk)
            }
            let now = ProcessInfo.processInfo.systemUptime
            if ended || now - lastReport >= 0.1 { progress(copied); lastReport = now }
        }
        try Task.checkCancellation()
        try output.synchronize()
    }
}
