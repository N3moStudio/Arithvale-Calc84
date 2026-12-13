#if os(iOS)
import Foundation
import Network
import CalcCore
import CalcMega

private final class MegaCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<String, Error>?
    private var result: Result<String, Error>?
    func install(_ continuation: CheckedContinuation<String, Error>) -> Bool {
        lock.lock()
        if let result { lock.unlock(); continuation.resume(with: result); return false }
        self.continuation = continuation; lock.unlock(); return true
    }
    func finish(_ result: Result<String, Error>) {
        lock.lock()
        guard self.result == nil else { lock.unlock(); return }
        self.result = result; let pending = continuation; continuation = nil; lock.unlock()
        pending?.resume(with: result)
    }
}

private let megaCallback: C84MegaCallback = { context, error, result in
    guard let context else { return }
    let completion = Unmanaged<MegaCompletion>.fromOpaque(context).takeRetainedValue()
    if error == 0 { completion.finish(.success(result.map(String.init(cString:)) ?? "")) }
    else {
        let failure: Error
        switch error {
        case -3, -4, -6: failure = CloudError.retry
        case -7: failure = VaultError.invalidBackup
        case -9: failure = CloudError.missing
        case -11: failure = CloudError.permission
        case -14, -15, -26: failure = CloudError.authentication
        case -17, -24, -29: failure = CloudError.quota
        case -18, -19: failure = CloudError.retry
        case -22: failure = CloudError.configuration
        case -23: failure = URLError(.secureConnectionFailed)
        default: failure = CloudError.service
        }
        completion.finish(.failure(failure))
    }
}

/// SDK 10.20 uses the process working directory for its database if passed nil.
/// Keep it in a separate protected cache per client, cleaned again on app launch.
final class MegaSessionCache {
    let directory: URL
    init() throws {
        directory = TemporaryFiles.directory.appendingPathComponent("mega-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.protectionKey: FileProtectionType.complete])
    }
    deinit { try? FileManager.default.removeItem(at: directory) }
}

/// Official MEGA SDK handles its account encryption and protocol. Arithen sends
/// only its own ciphertext through it; it never implements MEGA cryptography.
final class MegaStore: CloudStore, @unchecked Sendable {
    private let client: UnsafeMutableRawPointer
    private let cache: MegaSessionCache
    private let cellular: Bool
    private let monitor = NWPathMonitor()
    private let networkLock = NSLock()
#if DEBUG && targetEnvironment(simulator)
    private actor ProbeHandles {
        private var handles: [String: UInt64] = [:]
        func set(_ handle: UInt64?, for path: String) { handles[path] = handle }
        func get(_ path: String) -> UInt64? { handles[path] }
    }
    private let probeHandles = ProbeHandles()
#endif
    private var permitted = false
    private var networkKnown = false
    init(appKey: String, cellular: Bool) throws {
        let key = appKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, key.count <= 128, !key.utf8.contains(0) else { throw CloudError.configuration }
        let cache = try MegaSessionCache()
        guard let client = c84mega_create(key, cache.directory.path) else { throw CloudError.configuration }
        self.cache = cache; self.client = client; self.cellular = cellular
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let allowed = path.status == .satisfied && (cellular || !path.isExpensive) && !path.isConstrained
            self.networkLock.lock(); self.permitted = allowed; self.networkKnown = true; self.networkLock.unlock()
            if !allowed { c84mega_cancel(self.client) }
        }
        monitor.start(queue: DispatchQueue(label: "studio.n3mo.calc84.cloud-network"))
    }
    deinit { monitor.cancel(); c84mega_destroy(client) }
    private func networkState() -> (Bool, Bool) {
        networkLock.lock(); defer { networkLock.unlock() }; return (networkKnown, permitted)
    }
    private func checkNetwork() async throws {
        for _ in 0..<40 {
            try Task.checkCancellation()
            let (known, allowed) = networkState()
            if known { if !allowed { throw URLError(.dataNotAllowed) }; return }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        throw URLError(.notConnectedToInternet)
    }
    private func request(_ invoke: (C84MegaCallback?, UnsafeMutableRawPointer) -> Void) async throws -> String {
        try await checkNetwork()
        let completion = MegaCompletion()
        // Transfer quotas can wait indefinitely in the SDK. Bound the wait so a
        // paused/expired connection cannot leave the app permanently busy.
        let timeout = Task { [self] in
            do {
                try await Task.sleep(nanoseconds: 3600_000_000_000)
                completion.finish(.failure(CloudError.retry)); c84mega_cancel(client)
            } catch {}
        }
        defer { timeout.cancel() }
        let result: String = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard completion.install(continuation) else { return }
                invoke(megaCallback, Unmanaged.passRetained(completion).toOpaque())
            }
        } onCancel: { completion.finish(.failure(CancellationError())); c84mega_cancel(self.client) }
        try Task.checkCancellation(); return result
    }
    func signIn(email: String, password: String, code: String) async throws -> String {
        let session: String
        do {
            session = try await request { c84mega_login(client, email, password, code, $0, $1) }
        } catch CloudError.missing {
            // A rejected login is not a missing backup or a folder permission issue.
            throw CloudError.authentication
        } catch CloudError.permission {
            throw CloudError.authentication
        }
        guard !session.isEmpty else { throw CloudError.authentication }
        _ = try await request { c84mega_fetch(client, $0, $1) }
        return session
    }
    func resume(session: String) async throws {
        _ = try await request { c84mega_resume(client, session, $0, $1) }
        _ = try await request { c84mega_fetch(client, $0, $1) }
    }
    func refresh() async throws { _ = try await request { c84mega_fetch(client, $0, $1) } }
    func listPage(prefix: String, after: String?, limit: Int) async throws -> CloudListingPage {
        guard prefix == "c84/v1/", (1...CloudDiscovery.pageSize).contains(limit) else { throw CloudError.configuration }
        if after == nil { try await refresh() }
        let listing = try await request { c84mega_list(client, after ?? "", Int32(limit), $0, $1) }
        let paths = listing.split(separator: "\n").map(String.init)
        guard paths.count <= limit, paths == paths.sorted(), paths.allSatisfy({ $0 > (after ?? "") }) else { throw CloudError.service }
        return CloudListingPage(paths: paths, next: paths.count == limit ? paths.last : nil)
    }
    func size(path: String) async throws -> Int? {
        try CloudObjectPath.validateObjectPath(path); try await checkNetwork()
        let size = c84mega_size(client, "/" + path)
        return size < 0 ? nil : Int(size)
    }
    func upload(file: URL, path: String) async throws {
        try CloudObjectPath.validateObjectPath(path)
        try Self.validateUploadSource(file)
        let parts = path.split(separator: "/").map(String.init)
        var parent = "/"
        for part in parts.dropLast() {
            _ = try await request { c84mega_mkdir(client, parent, part, $0, $1) }
            parent += part + "/"
        }
        let result = try await request { c84mega_upload(client, file.path, parent, parts.last!, $0, $1) }
#if DEBUG && targetEnvironment(simulator)
        if CloudObjectPath.isTransferProbe(path) {
            guard let handle = UInt64(result), handle != UInt64.max else { throw CloudError.service }
            await probeHandles.set(handle, for: path)
        }
#else
        _ = result
#endif
    }
    static func validateUploadSource(_ file: URL) throws {
        // The SDK also accepts directories and uploads them recursively.
        guard file.isFileURL else { throw VaultError.invalidBackup }
        let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else { throw VaultError.invalidBackup }
    }
#if DEBUG && targetEnvironment(simulator)
    func removeProbe(path: String) async throws {
        guard CloudObjectPath.isTransferProbe(path), let filename = path.split(separator: "/").last else {
            throw CloudError.unsafeEndpoint
        }
        guard let handle = await probeHandles.get(path) else {
            // A failed upload may have no handle. Never delete an unowned node.
            guard try await size(path: path) == nil else { throw CloudError.permission }
            return
        }
        _ = try await request { c84mega_remove_probe(client, String(filename), handle, $0, $1) }
        try await refresh()
        guard try await size(path: path) == nil else { throw CloudError.service }
        await probeHandles.set(nil, for: path)
    }
#endif
    func download(path: String, to: URL, maximum: Int) async throws {
        guard let size = try await size(path: path) else { throw CloudError.missing }
        try await Self.receiveFile(size: size, maximum: maximum, to: to) { staged in
            _ = try await request { c84mega_download(client, "/" + path, staged.path, Int64(size), $0, $1) }
        }
    }
    /// Keep partial output and SDK sidecars private to this transfer. Cleanup
    /// must not erase a destination created by another writer during the wait.
    static func receiveFile(size: Int, maximum: Int, to: URL, receive: (URL) async throws -> Void) async throws {
        try Task.checkCancellation()
        guard size >= 0, size <= maximum else { throw VaultError.limit }
        let files = FileManager.default
        guard !files.fileExists(atPath: to.path) else { throw VaultError.exists }
        let directory = to.deletingLastPathComponent().appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.protectionKey: FileProtectionType.complete])
        defer { try? files.removeItem(at: directory) }
        let staged = directory.appendingPathComponent("ciphertext.bin")
        try await receive(staged)
        try Task.checkCancellation()
        let values = try staged.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard values.isRegularFile == true, values.fileSize == size else { throw VaultError.invalidBackup }
        guard !files.fileExists(atPath: to.path) else { throw VaultError.exists }
        try files.moveItem(at: staged, to: to)
    }
}
#endif
