import Foundation
#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif

/// Bounded-memory verification shared by folder backups and the system Save picker.
public enum BackupCopy {
    public static func digest(_ url: URL, progress: @Sendable (Int64, Int64) -> Void = { _, _ in }) throws -> Data {
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        var hash = SHA256()
        var reachedEnd = false
        let total = Int64(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
        var completed: Int64 = 0
        var lastReport = ProcessInfo.processInfo.systemUptime
        progress(0, total)
        while !reachedEnd {
            try Task.checkCancellation()
            try VaultStream.withChunkPool {
                if let bytes = try input.read(upToCount: VaultLimits.chunkBytes), !bytes.isEmpty {
                    hash.update(data: bytes)
                    completed += Int64(bytes.count)
                }
                else { reachedEnd = true }
            }
            let now = ProcessInfo.processInfo.systemUptime
            if reachedEnd || now - lastReport >= 0.1 {
                progress(completed, total)
                lastReport = now
            }
        }
        try Task.checkCancellation()
        return Data(hash.finalize())
    }

    public static func verify(_ url: URL, expected: Data, progress: @Sendable (Int64, Int64) -> Void = { _, _ in }) throws {
        guard try digest(url, progress: progress) == expected else { throw VaultError.invalidBackup }
    }

    /// Never replaces an earlier snapshot. Removes only a copy created by this operation.
    /// Used by explicit continued operations so copying itself is cancellable,
    /// rather than waiting until an opaque provider copy finishes to observe Stop.
    public static func copyCancellable(_ source: URL, to destination: URL, expected: Data,
                                       progress: @Sendable (BackupProgress) -> Void = { _ in }) throws {
        try Task.checkCancellation()
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let size = try input.seekToEnd()
        guard size <= UInt64(VaultLimits.backupBytes) else { throw VaultError.limit }
        try input.seek(toOffset: 0)
        let output = try ArithenBackupArchive.createExclusive(destination)
        var succeeded = false
        defer {
            try? output.close()
            if !succeeded { try? FileManager.default.removeItem(at: destination) }
        }
        var copied: Int64 = 0
        let total = Int64(size)
        var lastReport = ProcessInfo.processInfo.systemUptime
        progress(.init(stage: .savingCopy, completed: 0, total: total))
        while copied < total {
            try Task.checkCancellation()
            try VaultStream.withChunkPool {
                let count = min(VaultLimits.chunkBytes, Int(total - copied))
                guard let bytes = try input.read(upToCount: count), !bytes.isEmpty else { throw VaultError.changed }
                try output.write(contentsOf: bytes)
                copied += Int64(bytes.count)
            }
            let now = ProcessInfo.processInfo.systemUptime
            if copied == total || now - lastReport >= 0.1 {
                progress(.init(stage: .savingCopy, completed: copied, total: total)); lastReport = now
            }
        }
        guard (try input.read(upToCount: 1) ?? Data()).isEmpty else { throw VaultError.changed }
        try Task.checkCancellation()
        try output.synchronize(); try output.close()
        try verify(destination, expected: expected) { completed, total in
            progress(.init(stage: .checkingSavedCopy, completed: completed, total: total))
        }
        try Task.checkCancellation()
        succeeded = true
    }

    /// Existing automatic and import copy policy remains unchanged.
    public static func copy(_ source: URL, to destination: URL, expected: Data? = nil) throws {
        let expected = try expected ?? digest(source)
        try FileManager.default.copyItem(at: source, to: destination)
        do { try verify(destination, expected: expected) }
        catch {
            try? FileManager.default.removeItem(at: destination)
            throw error
        }
    }
}
