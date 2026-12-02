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
