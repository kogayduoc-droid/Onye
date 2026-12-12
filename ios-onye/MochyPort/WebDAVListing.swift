import Foundation

struct WebDAVRemoteBackup: Identifiable, Equatable {
    let name: String
    let bytes: Int64?
    let modified: Date?
    var id: String { name }
}

/// Chỉ đọc namespace DAV; tuyệt đối không gửi yêu cầu đến href máy chủ trả về.
final class WebDAVListingParser: NSObject, XMLParserDelegate {
    static let maximumBytes = 2_000_000
    static let maximumResponses = 5_000
    static let maximumMatches = 1_000
    private struct Properties {
        var typeSeen = false
        var collection = false
        var bytes: Int64?
        var modified: Date?
        var status: Int?
    }
    private struct Entry {
        var href = ""
        var hrefCount = 0
        var responseStatus: Int?
        var responseStatusSeen = false
        var typeSeen = false
        var collection = false
        var bytes: Int64?
        var modified: Date?
    }
    private let directory: URL
    private var path: [String] = []
    private var text = ""
    private var entry: Entry?
    private var properties: Properties?
    private var responseCount = 0
    private var recognized: [String: WebDAVRemoteBackup] = [:]
    private var rootValid = false
    private var failed = false

    private init(directory: URL) { self.directory = directory }

    static func parse(_ data: Data, directory: URL) -> [WebDAVRemoteBackup]? {
        guard !data.isEmpty, data.count <= maximumBytes, let xml = String(data: data, encoding: .utf8) else { return nil }
        let upper = xml.uppercased()
        guard !upper.contains("<!DOCTYPE"), !upper.contains("<!ENTITY") else { return nil }
        let delegate = WebDAVListingParser(directory: directory)
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse(), delegate.rootValid, !delegate.failed else { return nil }
        return delegate.recognized.values.sorted { lhs, rhs in
            if let left = lhs.modified, let right = rhs.modified, left != right { return left > right }
            if lhs.modified != nil && rhs.modified == nil { return true }
            if lhs.modified == nil && rhs.modified != nil { return false }
            return lhs.name < rhs.name
        }
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        path.append(namespaceURI == "DAV:" ? elementName : "#other")
        if path.count == 1 { rootValid = path == ["multistatus"] }
        switch path {
        case ["multistatus", "response"]:
            responseCount += 1
            if responseCount > Self.maximumResponses { failed = true; parser.abortParsing(); return }
            entry = Entry()
        case ["multistatus", "response", "propstat"]: properties = Properties()
        case ["multistatus", "response", "propstat", "prop", "resourcetype"]: properties?.typeSeen = true
        case ["multistatus", "response", "propstat", "prop", "resourcetype", "collection"]: properties?.collection = true
        case ["multistatus", "response", "href"]:
            entry?.hrefCount += 1; text = ""
        case ["multistatus", "response", "status"], ["multistatus", "response", "propstat", "status"],
             ["multistatus", "response", "propstat", "prop", "getcontentlength"],
             ["multistatus", "response", "propstat", "prop", "getlastmodified"]: text = ""
        default: break
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        switch path {
        case ["multistatus", "response", "href"], ["multistatus", "response", "status"],
             ["multistatus", "response", "propstat", "status"], ["multistatus", "response", "propstat", "prop", "getcontentlength"],
             ["multistatus", "response", "propstat", "prop", "getlastmodified"]:
            text += string
            if text.utf8.count > 8_000 { failed = true; parser.abortParsing() }
        default: break
        }
    }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch path {
        case ["multistatus", "response", "href"]: entry?.href = text
        case ["multistatus", "response", "status"]: entry?.responseStatusSeen = true; entry?.responseStatus = Self.status(text)
        case ["multistatus", "response", "propstat", "status"]: properties?.status = Self.status(text)
        case ["multistatus", "response", "propstat", "prop", "getcontentlength"]:
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty, value.utf8.allSatisfy({ (48...57).contains($0) }), let n = Int64(value), n >= 0 { properties?.bytes = n }
        case ["multistatus", "response", "propstat", "prop", "getlastmodified"]:
            properties?.modified = Self.httpDate(text)
        case ["multistatus", "response", "propstat"]:
            if let p = properties, let status = p.status, (200...299).contains(status) {
                if p.typeSeen {
                    let isCollection = (entry?.collection ?? false) || p.collection
                    entry?.typeSeen = true
                    entry?.collection = isCollection
                }
                if let bytes = p.bytes { entry?.bytes = bytes }
                if let modified = p.modified { entry?.modified = modified }
            }
            properties = nil
        case ["multistatus", "response"]:
            if let item = entry, item.hrefCount == 1, item.typeSeen, !item.collection,
               (!item.responseStatusSeen || (item.responseStatus.map { (200...299).contains($0) } ?? false)),
               let name = Self.validFilename(href: item.href, directory: directory), recognized[name] == nil {
                recognized[name] = WebDAVRemoteBackup(name: name, bytes: item.bytes, modified: item.modified)
                if recognized.count > Self.maximumMatches { failed = true; parser.abortParsing() }
            }
            entry = nil
        default: break
        }
        if !path.isEmpty { path.removeLast() }
    }
    static func status(_ raw: String) -> Int? {
        let parts = raw.split(whereSeparator: { $0 == " " || $0 == "\t" })
        guard parts.count >= 2, parts[0].hasPrefix("HTTP/"), parts[1].count == 3,
              parts[1].utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
        return Int(parts[1])
    }
    static func httpDate(_ raw: String) -> Date? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.utf8.count <= 100 else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE',' dd MMM yyyy HH':'mm':'ss zzz"
        formatter.isLenient = false
        return formatter.date(from: text)
    }

    static func validFilename(href: String, directory: URL) -> String? {
        let value = href.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.utf8.count <= 8_000 else { return nil }
        // Bảo đảm relative href được giải từ thư mục chứ không thay thành phần cuối của nó.
        guard var baseParts = URLComponents(url: directory, resolvingAgainstBaseURL: false) else { return nil }
        if !baseParts.percentEncodedPath.hasSuffix("/") { baseParts.percentEncodedPath += "/" }
        guard let base = baseParts.url,
              let resolved = URL(string: value, relativeTo: base)?.absoluteURL,
              let parts = URLComponents(url: resolved, resolvingAgainstBaseURL: false),
              parts.scheme?.lowercased() == "https", parts.user == nil, parts.password == nil,
              parts.query == nil, parts.fragment == nil,
              parts.host?.lowercased() == directory.host?.lowercased(), (parts.port ?? 443) == (directory.port ?? 443) else { return nil }
        let name = resolved.lastPathComponent
        guard WebDAVBackupPolicy.validFilename(name),
              resolved.path == directory.appendingPathComponent(name, isDirectory: false).path else { return nil }
        return name
    }
}

/// PROPFIND có giới hạn dữ liệu, không theo redirect và không lưu chứng thực.
final class WebDAVListTransfer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    enum Failure: Error { case invalid, tooLarge, network, rejected(Int), cancelled }
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Data, Error>?
    private var session: URLSession?
    private var task: URLSessionDataTask?
    private var status: Int?
    private var bytes = Data()
    private var started = false
    private var cancelled = false
    private var finished = false

    func start(_ request: URLRequest) async throws -> Data {
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock()
                guard !started, let url = request.url, url.scheme?.lowercased() == "https", url.host != nil,
                      request.httpMethod == "PROPFIND", request.value(forHTTPHeaderField: "Depth") == "1",
                      let body = request.httpBody, body.count <= 1_024 else {
                    lock.unlock(); continuation.resume(throwing: Failure.invalid); return
                }
                started = true
                if cancelled { lock.unlock(); continuation.resume(throwing: Failure.cancelled); return }
                self.continuation = continuation
                let config = URLSessionConfiguration.ephemeral
                config.timeoutIntervalForRequest = 30
                config.timeoutIntervalForResource = 120
                config.urlCredentialStorage = nil; config.httpCookieStorage = nil; config.urlCache = nil
                let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
                let task = session.dataTask(with: request)
                self.session = session; self.task = task
                lock.unlock(); task.resume()
            }
        }, onCancel: { self.cancel() })
    }
    func cancel() { lock.lock(); cancelled = true; let active = task; lock.unlock(); active?.cancel() }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard let response = response as? HTTPURLResponse else { completionHandler(.cancel); complete(.failure(Failure.network)); return }
        guard response.expectedContentLength <= Self.maximumBytes else { completionHandler(.cancel); complete(.failure(Failure.tooLarge)); return }
        lock.lock(); status = response.statusCode; lock.unlock(); completionHandler(.allow)
    }
    private static let maximumBytes = Int64(WebDAVListingParser.maximumBytes)
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock()
        let tooLarge = data.count > WebDAVListingParser.maximumBytes - bytes.count
        if !tooLarge { bytes.append(data) }
        lock.unlock()
        if tooLarge { dataTask.cancel(); complete(.failure(Failure.tooLarge)) }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock(); let code = status; let wasCancelled = cancelled; let result = bytes; lock.unlock()
        if wasCancelled { complete(.failure(Failure.cancelled)); return }
        if error != nil { complete(.failure(Failure.network)); return }
        guard let code = code else { complete(.failure(Failure.network)); return }
        if code == 207 { complete(.success(result)) } else { complete(.failure(Failure.rejected(code))) }
    }
    private func complete(_ result: Result<Data, Error>) {
        lock.lock()
        guard !finished, let continuation = continuation else { lock.unlock(); return }
        finished = true; self.continuation = nil
        let session = self.session; self.session = nil; task = nil
        lock.unlock(); continuation.resume(with: result); session?.finishTasksAndInvalidate()
    }
}
