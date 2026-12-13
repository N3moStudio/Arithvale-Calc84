import Foundation

#if DEBUG
extension CloudObjectPath {
    /// Restrict simulator cleanup to a single generated file outside every library.
    public static func isTransferProbe(_ path: String) -> Bool {
        let prefix = "c84/v1/transfer-probes/"
        guard path.hasPrefix(prefix), path.hasSuffix(".bin"), path.utf8.count == prefix.utf8.count + 40,
              let id = UUID(uuidString: String(path.dropFirst(prefix.count).dropLast(4))) else { return false }
        return path == prefix + id.uuidString.lowercased() + ".bin"
    }
}
#endif
