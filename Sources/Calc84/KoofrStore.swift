#if os(iOS)
import Foundation
import CalcCore

/// One fixed HTTPS WebDAV root and one app password per instance. Only a backup
/// creates folders. Signing in and discovering snapshots are read-only.
actor KoofrStore: CloudStore {
    private let authorization: String
    private let cellular: Bool
    private let protocolClasses: [AnyClass]?
    private var folders: Set<String> = []
    #if DEBUG && targetEnvironment(simulator)
    private var probes: Set<String> = []
    #endif

    init(email: String, password: String, cellular: Bool, protocolClasses: [AnyClass]? = nil) throws {
        let user = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !user.isEmpty, user.utf8.count <= 320, !user.contains(":"),
              !password.isEmpty, password.utf8.count <= 1024,
              !user.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              !password.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        else { throw CloudError.configuration }
        authorization = "Basic " + Data((user + ":" + password).utf8).base64EncodedString()
        self.cellular = cellular
        self.protocolClasses = protocolClasses
    }

    private func request(_ method: String, _ path: String) throws -> URLRequest {
        try Task.checkCancellation()
        if !path.isEmpty && path != "c84/" && path != "c84/v1/" {
            try CloudObjectPath.validateObjectPath(path.hasSuffix("/") ? String(path.dropLast()) : path)
        }
        guard let url = URL(string: KoofrDAV.root.absoluteString + path) else { throw CloudError.unsafeEndpoint }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(authorization, forHTTPHeaderField: "Authorization")
        request.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
        return request
    }

    private func send(_ request: URLRequest, upload: URL? = nil, destination: URL? = nil,
                      limit: Int = 8_192) async throws -> (Data, HTTPURLResponse) {
        try await CloudHTTP.run(request, upload: upload, destination: destination,
                                limit: limit, cellular: cellular, protocolClasses: protocolClasses)
    }

    private func check(_ status: Int, allowed: [Int] = [200]) throws {
        guard !allowed.contains(status) else { return }
        switch status {
        case 401: throw CloudError.authentication
        case 403: throw CloudError.permission
        case 404: throw CloudError.missing
        case 413, 507: throw CloudError.quota
        case 408, 423, 429, 500...599: throw CloudError.retry
        default: throw CloudError.service
        }
    }

    private func properties(_ path: String, children: Bool = false, collection: Bool = true) async throws -> [String: Bool] {
        var query = try request("PROPFIND", path)
        query.setValue(children ? "1" : "0", forHTTPHeaderField: "Depth")
        query.setValue("application/xml; charset=utf-8", forHTTPHeaderField: "Content-Type")
        query.httpBody = Data(#"<D:propfind xmlns:D="DAV:"><D:prop><D:resourcetype/></D:prop></D:propfind>"#.utf8)
        let (body, response) = try await send(query, limit: KoofrDAV.responseLimit)
        if children, response.statusCode == 404 { return [:] }
        try check(response.statusCode, allowed: [207])
        return try KoofrDAV.members(body, at: query.url!, collection: collection)
    }

    func connect() async throws {
        _ = try await properties("")
    }

    func refresh() async throws {
        folders.removeAll()
    }

    func listPage(prefix: String, after: String?, limit: Int) async throws -> CloudListingPage {
        guard prefix == "c84/v1/" else { throw CloudError.configuration }
        return try await KoofrDAV.page(after: after, limit: limit) { folder in
            try await self.properties(folder, children: true)
        }
    }

    func size(path: String) async throws -> Int? {
        try CloudObjectPath.validateObjectPath(path)
        let (_, response) = try await send(request("HEAD", path))
        if response.statusCode == 404 { return nil }
        try check(response.statusCode)
        guard let value = response.value(forHTTPHeaderField: "Content-Length"),
              value.utf8.allSatisfy({ (48...57).contains($0) }), let bytes = Int(value)
        else { throw CloudError.service }
        return bytes
    }

    func upload(file: URL, path: String) async throws {
        try CloudObjectPath.validateObjectPath(path)
        var folder = ""
        for component in path.split(separator: "/").dropLast() {
            folder += String(component) + "/"
            guard !folders.contains(folder) else { continue }
            let (_, response) = try await send(request("MKCOL", folder))
            if response.statusCode == 405 {
                // The resource exists. Confirm it is a collection before using it.
                _ = try await properties(folder)
            } else {
                try check(response.statusCode, allowed: [201])
            }
            folders.insert(folder)
        }
        var put = try request("PUT", path)
        put.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        #if DEBUG && targetEnvironment(simulator)
        let probe = CloudObjectPath.isTransferProbe(path)
        if probe { put.setValue("*", forHTTPHeaderField: "If-None-Match") }
        #endif
        let (_, response) = try await send(put, upload: file)
        try check(response.statusCode, allowed: [200, 201, 204])
        #if DEBUG && targetEnvironment(simulator)
        if probe { probes.insert(path) }
        #endif
    }

    func download(path: String, to: URL, maximum: Int) async throws {
        guard !FileManager.default.fileExists(atPath: to.path) else { throw VaultError.exists }
        guard let expected = try await size(path: path) else { throw CloudError.missing }
        try DownloadLength.validate(actual: expected, expected: expected, maximum: maximum)
        let (_, response) = try await send(request("GET", path), destination: to, limit: expected)
        do {
            try Task.checkCancellation()
            try check(response.statusCode)
            let actual = try to.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? -1
            try DownloadLength.validate(actual: actual, expected: expected, maximum: maximum)
            if let length = response.value(forHTTPHeaderField: "Content-Length"), Int(length) != expected {
                throw VaultError.invalidBackup
            }
        } catch {
            try? FileManager.default.removeItem(at: to)
            throw error
        }
    }

    #if DEBUG && targetEnvironment(simulator)
    func removeProbe(path: String) async throws {
        guard CloudObjectPath.isTransferProbe(path) else { throw CloudError.unsafeEndpoint }
        let (_, head) = try await send(request("HEAD", path))
        if head.statusCode == 404 { probes.remove(path); return }
        try check(head.statusCode)
        guard probes.contains(path) else { throw CloudError.permission }
        // WebDAV DELETE on a collection would be recursive. Require this run's
        // uploaded file to be a non-collection before issuing the request.
        _ = try await properties(path, collection: false)
        var remove = try request("DELETE", path)
        if let tag = head.value(forHTTPHeaderField: "ETag"), tag.hasPrefix("\""), tag.hasSuffix("\"") {
            remove.setValue(tag, forHTTPHeaderField: "If-Match")
        }
        let (_, response) = try await send(remove)
        try check(response.statusCode, allowed: [200, 204, 404])
        guard try await size(path: path) == nil else { throw CloudError.service }
        probes.remove(path)
    }
    #endif
}
#endif
