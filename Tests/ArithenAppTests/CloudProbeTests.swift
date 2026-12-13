#if DEBUG && targetEnvironment(simulator)
import Foundation
import XCTest
import CalcCore
@testable import Arithen

// No deletion API in CloudStore or in any iPhone build. Each adapter also
// requires evidence that this specific client uploaded the target.
private protocol ProbeTransport: CloudStore {
    func removeProbe(path: String) async throws
}
extension MegaStore: ProbeTransport {}
extension KoofrStore: ProbeTransport {}

/// Only synthetic encrypted data can enter this test. Translate every generated
/// object and catalog to a new random file, never a real account snapshot.
private actor ProbeNamespace: CloudStore {
    let writer: any ProbeTransport
    private var reader: any ProbeTransport
    private var names: [String: String] = [:]
    init(_ client: any ProbeTransport) { writer = client; reader = client }
    func reconnect(_ client: any ProbeTransport) { reader = client }
    func refresh() async throws { try await reader.refresh() }
    func size(path: String) async throws -> Int? {
        guard let target = names[path] else { return nil }
        return try await reader.size(path: target)
    }
    func upload(file: URL, path: String) async throws {
        guard names[path] == nil, names.count < 4 else { throw VaultError.exists }
        let target = "c84/v1/transfer-probes/" + UUID().uuidString.lowercased() + ".bin"
        guard CloudObjectPath.isTransferProbe(target), try await writer.size(path: target) == nil else {
            throw VaultError.exists
        }
        names[path] = target
        try await writer.upload(file: file, path: target)
    }
    func download(path: String, to: URL, maximum: Int) async throws {
        guard let target = names[path] else { throw CloudError.missing }
        try await reader.download(path: target, to: to, maximum: maximum)
    }
    func listPage(prefix: String, after: String?, limit: Int) async throws -> CloudListingPage {
        // Account discovery is tested separately. Never inspect a user's catalogs here.
        throw CloudError.configuration
    }
    func clean() async throws {
        var failed = false
        for name in names.values {
            do { try await writer.removeProbe(path: name) }
            catch { failed = true }
        }
        if failed { throw CloudError.service }
    }
}

private actor LocalProbe: ProbeTransport {
    private var files: [String: Data] = [:]
    func size(path: String) async throws -> Int? { files[path]?.count }
    func upload(file: URL, path: String) async throws {
        guard CloudObjectPath.isTransferProbe(path), files[path] == nil else { throw CloudError.unsafeEndpoint }
        files[path] = try Data(contentsOf: file)
    }
    func download(path: String, to: URL, maximum: Int) async throws {
        guard let bytes = files[path], bytes.count <= maximum else { throw CloudError.missing }
        try bytes.write(to: to, options: .withoutOverwriting)
    }
    func listPage(prefix: String, after: String?, limit: Int) async throws -> CloudListingPage {
        throw CloudError.configuration
    }
    func removeProbe(path: String) async throws {
        guard CloudObjectPath.isTransferProbe(path), files.removeValue(forKey: path) != nil else {
            throw CloudError.unsafeEndpoint
        }
    }
}

final class CloudProbeTests: XCTestCase {
    private struct Input: Decodable {
        let nonce: String
        let provider: String
        let email, password, appKey, session: String
    }

    func testOnlyExactProbePathsCanBeRemoved() {
        let prefix = "c84/v1/transfer-probes/"
        let name = "abcdef01-2345-4678-9012-3456789abcde.bin"
        XCTAssertTrue(CloudObjectPath.isTransferProbe(prefix + name))
        for path in [prefix, prefix + name.uppercased(), prefix + "../" + name, prefix + name + "/",
                     prefix + name + ".enc", "c84/v1/objects/" + name, prefix + "no.bin", prefix + name + "?q"] {
            XCTAssertFalse(CloudObjectPath.isTransferProbe(path))
        }
    }

    func testConfiguredTransfer() async throws {
        let library = try FileManager.default.url(for: .libraryDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
        let file = library.appendingPathComponent("arithen-probe-input.json")
        guard FileManager.default.fileExists(atPath: file.path) else {
            throw XCTSkip("Run with Scripts/cloud_probe.py on a disposable simulator.")
        }
        let input = try JSONDecoder().decode(Input.self, from: Data(contentsOf: file))
        try FileManager.default.removeItem(at: file)
        var stage = "authentication"
        do {
            let provider: CloudProvider
            let writer: any ProbeTransport
            let reconnect: () async throws -> any ProbeTransport
            switch input.provider {
            case "loopback":
                provider = .koofr
                let local = LocalProbe()
                writer = local
                reconnect = { local }
            case "koofr":
                provider = .koofr
                reconnect = {
                    let client = try KoofrStore(email: input.email, password: input.password, cellular: true)
                    try await client.connect()
                    return client
                }
                writer = try await reconnect()
            case "mega":
                provider = .mega
                let client = try MegaStore(appKey: input.appKey, cellular: true)
                let session: String
                if !input.session.isEmpty {
                    session = input.session
                    try await client.resume(session: session)
                } else {
                    session = try await client.signIn(email: input.email, password: input.password, code: "")
                }
                writer = client
                reconnect = {
                    let resumed = try MegaStore(appKey: input.appKey, cellular: true)
                    try await resumed.resume(session: session)
                    return resumed
                }
            default: throw CloudError.configuration
            }

            let store = ProbeNamespace(writer)
            do {
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
                defer { try? FileManager.default.removeItem(at: folder) }
                let key = VaultCode.generateRecovery()
                let source = VaultRepository(root: folder.appendingPathComponent("source"))
                try source.create(password: key)
                let bytes = Data(repeating: 0xA7, count: 65_543)
                let item = try source.add(data: bytes, name: "fixture.bin", contentType: "public.data")
                let blocked = try source.add(data: Data([7]), name: "excluded.bin", contentType: "public.data")
                try source.setCloudPolicy(.init(mode: .automatic, blocked: [blocked.id]), provider: provider)

                stage = "upload and readback"
                let first = try source.cloudPlan(provider: provider)
                guard first.itemIDs == [item.id], first.snapshot.records.count == 1 else { throw VaultError.invalidBackup }
                let digest = try await CloudTransfer.upload(first, store: store, scratch: folder, progress: { _ in })
                var receipt = CloudReceipt()
                receipt.vaultID = first.snapshot.vaultID
                receipt.snapshotID = first.snapshot.id
                receipt.catalogSHA256 = digest
                receipt.revision = first.revision
                receipt.saved = Date()
                guard try source.automaticCloudPlan(provider: provider, receipt: receipt) == nil else { throw VaultError.changed }
                stage = "incremental backup"
                let second = try source.add(data: Data([1, 2, 3]), name: "another.bin", contentType: "public.data")
                guard let update = try source.automaticCloudPlan(provider: provider, receipt: receipt),
                      update.itemIDs == [item.id, second.id], update.snapshot.records.count == 2 else { throw VaultError.invalidBackup }
                let checksum = try await CloudTransfer.upload(update, store: store, scratch: folder, progress: { _ in })
                source.lock()
                stage = "reconnect"
                let reader = try await reconnect()
                await store.reconnect(reader)
                stage = "restore"
                let catalog = folder.appendingPathComponent("snapshot")
                try await store.download(path: update.snapshot.path, to: catalog, maximum: CloudSnapshot.maximumBytes)
                guard try CloudBackup.hash(catalog) == checksum else { throw VaultError.changed }
                let snapshot = try CloudSnapshot.decode(Data(contentsOf: catalog))
                guard try VaultRepository.validateCloudRecovery(snapshot, password: key) == 2 else { throw VaultError.invalidBackup }
                let archive = folder.appendingPathComponent("result.arithenbackup")
                try await CloudTransfer.download(snapshot, store: store, scratch: folder, destination: archive, progress: { _ in })
                let restored = VaultRepository(root: folder.appendingPathComponent("restored"))
                try restored.restore(from: archive, password: key)
                guard restored.items.count == 2, try restored.contents(of: item.id) == bytes,
                      try restored.contents(of: second.id) == Data([1, 2, 3]) else { throw VaultError.invalidBackup }
            } catch {
                let failedStage = stage
                stage = "cleanup"
                try await store.clean()
                stage = failedStage
                throw error
            }
            stage = "cleanup"
            try await store.clean()
            stage = "completion"
            try Data(input.nonce.utf8).write(to: library.appendingPathComponent("arithen-probe-passed"), options: .withoutOverwriting)
        } catch {
            // Never forward SDK errors, URLs, headers or test credentials to public logs.
            XCTFail("Transfer check failed during " + stage)
        }
    }
}
#endif
