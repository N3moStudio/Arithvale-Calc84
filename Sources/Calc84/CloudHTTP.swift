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
#endif
