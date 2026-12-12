import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// Only immediate child names are returned. A WebDAV href is never a request URL.
public enum KoofrDAV {
    public static let root = URL(string: "https://app.koofr.net/dav/Koofr/")!
    public static let responseLimit = 4 * 1024 * 1024

    public static func members(_ data: Data, at resource: URL, collection: Bool = true) throws -> [String: Bool] {
        guard data.count <= responseLimit, !data.contains(0), String(data: data, encoding: .utf8) != nil,
              data.range(of: Data("<!DOCTYPE".utf8)) == nil, data.range(of: Data("<!ENTITY".utf8)) == nil
        else { throw CloudError.service }
        let reader = DAVReader(parent: resource.path)
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = reader
        let parsed = parser.parse()
        try Task.checkCancellation()
        if let error = reader.failure { throw error }
        guard parsed, parser.parserError == nil, reader.selfCollection == collection else { throw CloudError.service }
        return reader.children
    }

    /// WebDAV has no listing cursor. Bound one interaction to 25 Depth: 1 requests,
    /// and allow advancing even through vaults containing no completed snapshots.
    public static func page(after: String?, limit: Int,
                            list: (String) async throws -> [String: Bool]) async throws -> CloudListingPage {
        guard (1...CloudDiscovery.pageSize).contains(limit) else { throw CloudError.configuration }
        let cursor = after ?? ""
        let folders = try await list("c84/v1/")
        let scopes = folders.compactMap { name, isDirectory -> String? in
            guard isDirectory, name.utf8.count == 36, UUID(uuidString: name) != nil else { return nil }
            let scope = "c84/v1/" + name + "/snapshots/"
            return scope + "~" > cursor ? scope : nil
        }.sorted()
        var paths: [String] = []
        for (index, scope) in scopes.prefix(24).enumerated() {
            try Task.checkCancellation()
            let entries = try await list(scope)
            let catalogs = entries.compactMap { name, isDirectory -> String? in
                guard !isDirectory, name.hasSuffix(".c84cloud"), name.utf8.count == 45,
                      UUID(uuidString: String(name.dropLast(9))) != nil, scope + name > cursor else { return nil }
                return scope + name
            }.sorted()
            if catalogs.count > limit - paths.count {
                paths.append(contentsOf: catalogs.prefix(limit - paths.count))
                return CloudListingPage(paths: paths, next: paths.last)
            }
            paths += catalogs
            if paths.count == limit || index == 23 {
                // '~' sorts above every valid snapshot UUID in this completed scope.
                return CloudListingPage(paths: paths, next: index + 1 < scopes.count ? scope + "~" : nil)
            }
        }
        return CloudListingPage(paths: paths, next: nil)
    }
}

private final class DAVReader: NSObject, XMLParserDelegate {
    let parent: String
    var children: [String: Bool] = [:]
    var selfCollection: Bool?
    var failure: CloudError?
    private var stack: [String] = []
    private var text = ""
    private var href: String?
    private var collection: Bool?
    private var property: Bool?
    private var status: Int?

    init(parent: String) {
        self.parent = parent.hasSuffix("/") ? String(parent.dropLast()) : parent
    }

    func parser(_ parser: XMLParser, didStartElement element: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String]) {
        guard stack.count < 16, !Task.isCancelled else { parser.abortParsing(); return }
        stack.append(namespaceURI == "DAV:" ? element : "")
        text = ""
        switch stack {
        case ["multistatus", "response"]: href = nil; collection = nil
        case ["multistatus", "response", "propstat"]: property = nil; status = nil
        case ["multistatus", "response", "propstat", "prop", "resourcetype"]: property = false
        case ["multistatus", "response", "propstat", "prop", "resourcetype", "collection"]: property = true
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard text.utf8.count + string.utf8.count <= 4096 else { parser.abortParsing(); return }
        text += string
    }

    func parser(_ parser: XMLParser, didEndElement element: String, namespaceURI: String?, qualifiedName: String?) {
        defer { stack.removeLast(); text = "" }
        switch stack {
        case ["multistatus", "response", "href"]:
            guard href == nil else { parser.abortParsing(); return }
            href = text.trimmingCharacters(in: .whitespacesAndNewlines)
        case ["multistatus", "response", "propstat", "status"], ["multistatus", "response", "status"]:
            let fields = text.split(whereSeparator: { $0.isWhitespace })
            guard fields.count >= 2, fields[0].hasPrefix("HTTP/"), let code = Int(fields[1]) else {
                parser.abortParsing(); return
            }
            if code == 401 || code == 403 {
                failure = code == 401 ? .authentication : .permission
                parser.abortParsing(); return
            }
            status = code
        case ["multistatus", "response", "propstat"]:
            if status == 200, let property { collection = property }
        case ["multistatus", "response"]:
            guard let href, let collection else { parser.abortParsing(); return }
            add(href, collection: collection, parser: parser)
        default: break
        }
    }

    private func add(_ href: String, collection: Bool, parser: XMLParser) {
        guard let url = URLComponents(string: href), url.user == nil, url.password == nil,
              url.query == nil, url.fragment == nil,
              (url.scheme == nil && url.host == nil && url.port == nil) ||
                (url.scheme == "https" && url.host == KoofrDAV.root.host && (url.port == nil || url.port == 443))
        else { return }
        var path = url.percentEncodedPath
        if path.hasSuffix("/") { path.removeLast() }
        if path == parent {
            guard selfCollection == nil else { parser.abortParsing(); return }
            selfCollection = collection
        } else if path.hasPrefix(parent + "/") {
            let child = String(path.dropFirst(parent.count + 1))
            guard !child.isEmpty, !child.contains("/"), !child.contains("%"), child != ".", child != ".." else { return }
            guard children.count < 16_384, children[child] == nil else { parser.abortParsing(); return }
            children[child] = collection
        }
    }
}
