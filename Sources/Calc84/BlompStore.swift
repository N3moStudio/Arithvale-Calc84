#if os(iOS)
import Foundation
import CalcCore

/// A bounded HTTP request. Redirects are refused so tokens cannot leak to a
/// different host. No cookies, disk cache, analytics or relaxed TLS settings.
final class CloudHTTP: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let mutex = NSLock()
    private var continuation: CheckedContinuation<(Data, HTTPURLResponse), Error>?
    private var task: URLSessionTask?
    private var cancelled = false
    private var session: URLSession?
    // The session's serial delegate queue owns the response and body state once started.
    private var response: HTTPURLResponse?
    private var data = Data()
    private var output: FileHandle?
    private var bodyError: Error?
    private var count = 0
    private let limit: Int
    private init(limit: Int) { self.limit = limit }
    static func run(_ request: URLRequest, upload: URL? = nil, destination: URL? = nil,
                    limit: Int, cellular: Bool, protocolClasses: [AnyClass]? = nil) async throws -> (Data, HTTPURLResponse) {
        let operation = CloudHTTP(limit: limit)
        var createdDestination = false
        do {
            if let destination {
                try Data().write(to: destination, options: [.withoutOverwriting, .completeFileProtection])
                createdDestination = true
                operation.output = try FileHandle(forWritingTo: destination)
            }
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { completion in
                    operation.mutex.lock()
                    if operation.cancelled {
                        operation.mutex.unlock()
                        completion.resume(throwing: CancellationError())
                        return
                    }
                    operation.continuation = completion
                    let config = URLSessionConfiguration.ephemeral
                    if let protocolClasses { config.protocolClasses = protocolClasses }
                    config.urlCache = nil; config.httpCookieStorage = nil
                    config.allowsCellularAccess = cellular
                    config.allowsExpensiveNetworkAccess = cellular
                    config.allowsConstrainedNetworkAccess = false
                    config.timeoutIntervalForRequest = 60; config.timeoutIntervalForResource = 3600
                    let session = URLSession(configuration: config, delegate: operation, delegateQueue: nil)
                    operation.session = session
                    let task: URLSessionTask = upload.map { session.uploadTask(with: request, fromFile: $0) } ?? session.dataTask(with: request)
                    operation.task = task
                    task.resume()
                    operation.mutex.unlock()
                }
            } onCancel: {
                let task = operation.mutex.withLock {
                    operation.cancelled = true
                    return operation.task
                }
                task?.cancel()
            }
        } catch {
            try? operation.output?.close(); operation.output = nil
            if createdDestination, let destination { try? FileManager.default.removeItem(at: destination) }; throw error
        }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard let http = response as? HTTPURLResponse,
              dataTask.originalRequest?.httpMethod == "HEAD" || response.expectedContentLength <= Int64(limit) else {
            bodyError = CloudError.service
            completionHandler(.cancel); return
        }
        self.response = http; completionHandler(.allow)
    }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard bodyError == nil else { return }
        count += data.count
        guard count <= limit else {
            bodyError = CloudError.service
            dataTask.cancel()
            return
        }
        do { if let output { try output.write(contentsOf: data) } else { self.data.append(data) } }
        catch {
            bodyError = error
            dataTask.cancel()
        }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        var failure = bodyError ?? error
        do { try output?.close() } catch { if failure == nil { failure = error } }
        output = nil
        let (completion, wasCancelled) = mutex.withLock {
            let completion = continuation
            continuation = nil
            self.task = nil
            self.session = nil
            return (completion, cancelled)
        }
        session.finishTasksAndInvalidate()
        if wasCancelled { completion?.resume(throwing: CancellationError()) }
        else if let failure { completion?.resume(throwing: failure) }
        else if let response { completion?.resume(returning: (data, response)) }
        else { completion?.resume(throwing: CloudError.service) }
    }
}

actor BlompStore: CloudStore {
    private let email: String
    private let password: String
    private let cellular: Bool
    private let protocolClasses: [AnyClass]?
    private var base: URL?
    private var token: String?
    init(email: String, password: String, cellular: Bool, protocolClasses: [AnyClass]? = nil) {
        self.email = email; self.password = password; self.cellular = cellular
        self.protocolClasses = protocolClasses
    }
    private func send(_ request: URLRequest, destination: URL? = nil, limit: Int = 8192) async throws -> (Data, HTTPURLResponse) {
        try Task.checkCancellation()
        return try await CloudHTTP.run(request, destination: destination,
                                       limit: limit, cellular: cellular, protocolClasses: protocolClasses)
    }
    func connect() async throws {
        base = nil; token = nil
        var request = URLRequest(url: URL(string: "https://authenticate.blomp.com/v2.0/tokens")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["auth": ["tenantName": "storage",
            "passwordCredentials": ["username": email, "password": password]]])
        let (data, response) = try await send(request, limit: 1024 * 1024)
        try Self.check(response.statusCode)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any], let access = json["access"] as? [String: Any],
              let token = (access["token"] as? [String: Any])?["id"] as? String, !token.isEmpty, token.utf8.count < 16384,
              token.utf8.allSatisfy({ (33...126).contains($0) }),
              let services = access["serviceCatalog"] as? [[String: Any]],
              let service = services.first(where: { $0["type"] as? String == "object-store" }),
              let endpoint = (service["endpoints"] as? [[String: Any]])?.first?["publicURL"] as? String else { throw CloudError.authentication }
        let base = try BlompEndpoint.storage(endpoint)
        let container = try BlompEndpoint.container(base: base, name: email)
        // Check one object, not up to 25,000 while searching for a recovery catalog.
        _ = try await objectNames(container: container, token: token, marker: "", limit: 1)
        try Task.checkCancellation()
        self.base = base; self.token = token
    }
    private func request(path: String, method: String) throws -> URLRequest {
        guard let base, let token else { throw CloudError.configuration }
        let url = try BlompEndpoint.object(base: base, container: email, path: path)
        var request = URLRequest(url: url); request.httpMethod = method
        request.setValue(token, forHTTPHeaderField: "X-Auth-Token")
        return request
    }
    private func objectNames(container: URL, token: String, marker: String, limit: Int) async throws -> [String] {
        guard var url = URLComponents(url: container, resolvingAgainstBaseURL: false) else { throw CloudError.unsafeEndpoint }
        url.queryItems = [URLQueryItem(name: "format", value: "json"), URLQueryItem(name: "prefix", value: "c84/v1/"),
                          URLQueryItem(name: "limit", value: String(limit)), URLQueryItem(name: "marker", value: marker)]
        guard let endpoint = url.url else { throw CloudError.unsafeEndpoint }
        var request = URLRequest(url: endpoint)
        request.setValue(token, forHTTPHeaderField: "X-Auth-Token")
        let (data, response) = try await send(request, limit: 2 * 1024 * 1024)
        if response.statusCode == 204, data.isEmpty { return [] }
        try Self.check(response.statusCode)
        guard let names = try? JSONDecoder().decode([ObjectName].self, from: data).map(\.name),
              names.count <= limit else { throw CloudError.service }
        var previous = marker
        for name in names {
            guard name.hasPrefix("c84/v1/"), name > previous, name.utf8.count <= 1024 else { throw CloudError.service }
            previous = name
        }
        return names
    }
    func listPage(prefix: String, after: String?, limit: Int) async throws -> CloudListingPage {
        guard prefix == "c84/v1/", (1...CloudDiscovery.pageSize).contains(limit),
              let base, let token else { throw CloudError.configuration }
        let container = try BlompEndpoint.container(base: base, name: email)
        var marker = after ?? ""
        var catalogs: [String] = []
        // Bound each interaction to 25 provider requests. If exhausted, expose the
        // continuation rather than declaring the account too large to recover.
        for _ in 0..<25 {
            let names = try await objectNames(container: container, token: token, marker: marker, limit: 1000)
            for name in names {
                marker = name
                if name.hasSuffix(".c84cloud") { catalogs.append(name) }
                if catalogs.count == limit { return .init(paths: catalogs, next: marker) }
            }
            if names.count < 1000 { return .init(paths: catalogs, next: nil) }
        }
        return .init(paths: catalogs, next: marker)
    }
    func size(path: String) async throws -> Int? {
        let (_, response) = try await send(request(path: path, method: "HEAD"))
        if response.statusCode == 404 { return nil }
        try Self.check(response.statusCode)
        // Only a real 404 may be treated as a missing backup.
        guard let header = response.value(forHTTPHeaderField: "Content-Length"),
              header.utf8.allSatisfy({ (48...57).contains($0) }),
              let length = Int(header) else { throw CloudError.service }
        return length
    }
    func upload(file: URL, path: String) async throws {
        // Legacy Blomp connections are read-only, even if a stale caller attempts a backup.
        throw CloudError.permission
    }
    func download(path: String, to: URL, maximum: Int) async throws {
        guard !FileManager.default.fileExists(atPath: to.path) else { throw CloudError.service }
        guard let expected = try await size(path: path) else { throw CloudError.missing }
        try DownloadLength.validate(actual: expected, expected: expected, maximum: maximum)
        let (_, response) = try await send(request(path: path, method: "GET"), destination: to, limit: expected)
        do {
            try Task.checkCancellation()
            try Self.check(response.statusCode)
            let actual = try to.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? -1
            try DownloadLength.validate(actual: actual, expected: expected, maximum: maximum)
            if let advertised = response.value(forHTTPHeaderField: "Content-Length") {
                guard let length = Int(advertised) else { throw VaultError.invalidBackup }
                try DownloadLength.validate(actual: actual, expected: length, maximum: maximum)
            }
        } catch { try? FileManager.default.removeItem(at: to); throw error }
    }
    private struct ObjectName: Decodable { let name: String }
    private static func check(_ status: Int) throws {
        switch status {
        case 200: return
        case 401: throw CloudError.authentication
        case 403: throw CloudError.permission
        case 404: throw CloudError.missing
        case 413, 507: throw CloudError.quota
        case 408, 429, 500...599: throw CloudError.retry
        default: throw CloudError.service
        }
    }
}
#endif
