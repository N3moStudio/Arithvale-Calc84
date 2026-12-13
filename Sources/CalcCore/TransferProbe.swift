import Foundation

extension CloudObjectPath {
    /// The app and the simulator use a namespace outside every library.
    public static func newTransferProbe() -> String {
        "c84/v1/transfer-probes/" + UUID().uuidString.lowercased() + ".bin"
    }

    /// A valid name is necessary but never sufficient for cleanup. Each
    /// client must also prove that it created the exact file it removes.
    public static func isTransferProbe(_ path: String) -> Bool {
        let prefix = "c84/v1/transfer-probes/"
        guard path.hasPrefix(prefix), path.hasSuffix(".bin"), path.utf8.count == prefix.utf8.count + 40,
              let id = UUID(uuidString: String(path.dropFirst(prefix.count).dropLast(4))) else { return false }
        return path == prefix + id.uuidString.lowercased() + ".bin"
    }
}
