#if os(iOS)
import Foundation
import CryptoKit
import CalcCore

/// Only the connection test and the simulator rehearsal use this interface.
/// CloudStore itself has no remote deletion API. Each adapter independently
/// checks a one-time upload receipt and the exact test-only path.
protocol CloudProbeTransport: CloudStore {
    func removeProbe(path: String) async throws
}

enum CloudConnectionTestError: LocalizedError {
    case collision, verification, cleanup, timeout

    var errorDescription: String? {
        switch self {
        case .collision:
            return "The test filename was already in use. No file was changed. Try again."
        case .verification:
            return "The downloaded test file did not match. Try testing the connection again."
        case .cleanup:
            return "Could not confirm cleanup. A small encrypted sample may remain in c84/v1/transfer-probes."
        case .timeout:
            return "The connection test timed out. Check your connection and try again."
        }
    }
}

enum CloudConnectionTest {
    /// The caller checks the approved account and provides a private scratch
    /// directory. No library, backup, recovery key or user file is an input.
    static func run(store: any CloudStore, scratch: URL) async throws {
        try Task.checkCancellation()
        guard let client = store as? any CloudProbeTransport else { throw CloudError.configuration }
        let path = CloudObjectPath.newTransferProbe()
        let context = Data(path.utf8)
        let clear = Data(repeating: 0xa7, count: 4096)
        let key = SymmetricKey(size: .bits256)
        guard let sealed = try AES.GCM.seal(clear, using: key, authenticating: context).combined else {
            throw CloudConnectionTestError.verification
        }
        let files = FileManager.default
        let folder = scratch.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: folder, withIntermediateDirectories: false,
                                  attributes: [.protectionKey: FileProtectionType.complete])
        defer { try? files.removeItem(at: folder) }
        let source = folder.appendingPathComponent("sample.bin")
        let copy = folder.appendingPathComponent("readback.bin")
        try sealed.write(to: source, options: [.withoutOverwriting, .completeFileProtection])

        try await bounded(seconds: 30) {
            try await client.refresh()
            guard try await client.size(path: path) == nil else { throw CloudConnectionTestError.collision }
        }
        try Task.checkCancellation()
        var failure: Error?
        do {
            try await bounded(seconds: 90) {
                try await client.upload(file: source, path: path)
                try Task.checkCancellation()
                try await client.refresh()
                do {
                    try await client.download(path: path, to: copy, maximum: sealed.count)
                } catch CloudError.missing {
                    // Some providers take a moment to publish a successful write.
                    // Never retry the upload or accept bytes from a partial read.
                    if files.fileExists(atPath: copy.path) { try files.removeItem(at: copy) }
                    try await Task.sleep(nanoseconds: 1_000_000_000)
                    try await client.refresh()
                    try await client.download(path: path, to: copy, maximum: sealed.count)
                }
                try Task.checkCancellation()
                let read = try Data(contentsOf: copy)
                guard read == sealed,
                      let opened = try? AES.GCM.open(AES.GCM.SealedBox(combined: read),
                                                     using: key, authenticating: context),
                      opened == clear else { throw CloudConnectionTestError.verification }
            }
        } catch { failure = error }

        // A cancelled parent would abort cleanup immediately. Give just the
        // owning client a separate bounded attempt, then propagate the failure.
        let cleanup = Task {
            try await bounded(seconds: 30) {
                try await client.removeProbe(path: path)
            }
        }
        do { try await cleanup.value }
        catch { throw CloudConnectionTestError.cleanup }
        try Task.checkCancellation()
        if let failure { throw failure }
    }

    private static func bounded(seconds: UInt64,
                                _ work: @escaping @Sendable () async throws -> Void) async throws {
        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { try await work() }
            group.addTask {
                try await Task.sleep(nanoseconds: seconds * 1_000_000_000)
                throw CloudConnectionTestError.timeout
            }
            defer { group.cancelAll() }
            _ = try await group.next()
        }
    }
}
#endif
