/// Object names shared by the MEGA and Koofr adapters. Restrict every component
/// to literal ASCII so it has the same meaning as a WebDAV path and an SDK name.
public enum CloudObjectPath {
    public static func validateObjectPath(_ path: String) throws {
        guard path.hasPrefix("c84/v1/"), path.utf8.count < 512 else { throw CloudError.unsafeEndpoint }
        for part in path.split(separator: "/", omittingEmptySubsequences: false) {
            guard !part.isEmpty, part != ".", part != "..",
                  part.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" || $0 == ".") })
            else { throw CloudError.unsafeEndpoint }
        }
    }
}
