import Foundation

public enum BlompEndpoint {
    /// Blomp's catalog may advertise legacy HTTP. Only its known HTTPS host is
    /// usable; never follow the advertised HTTP URL or relax certificate checks.
    public static func storage(_ advertised: String) throws -> URL {
        guard var url = URLComponents(string: advertised),
              ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
              ["swiftproxy.acs.ai.net", "swiftproxy.blomp.com"].contains(url.host?.lowercased() ?? ""),
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              [nil, 443, 8080, 80].contains(url.port) else { throw CloudError.unsafeEndpoint }
        let prefix = "/v1/AUTH_"
        var path = url.percentEncodedPath
        if path.hasSuffix("/") { path.removeLast() }
        guard path.hasPrefix(prefix), path.count > prefix.count,
              path.dropFirst(prefix.count).allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
        else { throw CloudError.unsafeEndpoint }
        url.percentEncodedPath = path
        url.scheme = "https"; url.port = nil
        guard let result = url.url else { throw CloudError.unsafeEndpoint }
        return result
    }
    /// Use the same single, literal container component for discovery and object transfers.
    public static func container(base: URL, name: String) throws -> URL {
        guard !name.isEmpty, name != ".", name != "..", name.utf8.count <= 320,
              !name.contains("/"), !name.contains("\\"),
              !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        else { throw CloudError.unsafeEndpoint }
        return try storage(base.absoluteString).appendingPathComponent(name)
    }
    public static func validateObjectPath(_ path: String) throws {
        guard path.hasPrefix("c84/v1/"), path.count < 512,
              path.split(separator: "/", omittingEmptySubsequences: false).allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && $0.utf8.allSatisfy({ (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || [45,46,95].contains($0) }) }) else { throw CloudError.unsafeEndpoint }
    }
    public static func object(base: URL, container: String, path: String) throws -> URL {
        try validateObjectPath(path)
        return try Self.container(base: base, name: container).appendingPathComponent(path)
    }
}
