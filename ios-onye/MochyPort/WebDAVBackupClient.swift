import Foundation

/// Không theo redirect, không lưu cookie/chứng chỉ xác thực, giới hạn cả phản hồi của PUT.
final class WebDAVPutTransfer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    enum Failure: Error { case invalid, tooLarge, network, rejected(Int), cancelled }
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var session: URLSession?
    private var task: URLSessionDataTask?
    private var status: Int?
    private var responseBytes = 0
    private var started = false
    private var cancelled = false
    private var finished = false

    func start(_ request: URLRequest) async throws {
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                lock.lock()
                guard !started, let url = request.url, url.scheme?.lowercased() == "https", url.host != nil,
                      request.httpMethod == "PUT", let body = request.httpBody, !body.isEmpty,
                      body.count <= WebDAVBackupPolicy.maximumBackupBytes,
                      request.value(forHTTPHeaderField: "If-None-Match") == "*" else {
                    lock.unlock(); continuation.resume(throwing: Failure.invalid); return
                }
                started = true
                if cancelled { lock.unlock(); continuation.resume(throwing: Failure.cancelled); return }
                self.continuation = continuation
                let config = URLSessionConfiguration.ephemeral
                config.timeoutIntervalForRequest = 30
                config.timeoutIntervalForResource = 300
                config.urlCredentialStorage = nil
                config.httpCookieStorage = nil
                config.urlCache = nil
                let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
                let task = session.dataTask(with: request)
                self.session = session; self.task = task
                lock.unlock()
                task.resume()
            }
        }, onCancel: { self.cancel() })
    }
    func cancel() {
        lock.lock(); cancelled = true; let active = task; lock.unlock()
        active?.cancel()
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard let http = response as? HTTPURLResponse else { completionHandler(.cancel); complete(.failure(Failure.network)); return }
        guard response.expectedContentLength <= Int64(WebDAVBackupPolicy.maximumResponseBytes) else {
            completionHandler(.cancel); complete(.failure(Failure.tooLarge)); return
        }
        lock.lock(); status = http.statusCode; lock.unlock()
        completionHandler(.allow)
    }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock()
        responseBytes += data.count
        let tooLarge = responseBytes > WebDAVBackupPolicy.maximumResponseBytes
        lock.unlock()
        if tooLarge { dataTask.cancel(); complete(.failure(Failure.tooLarge)) }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock(); let code = status; let wasCancelled = cancelled; lock.unlock()
        if wasCancelled { complete(.failure(Failure.cancelled)); return }
        if error != nil { complete(.failure(Failure.network)); return }
        guard let code = code else { complete(.failure(Failure.network)); return }
        if (200...299).contains(code) { complete(.success(Void())) }
        else { complete(.failure(Failure.rejected(code))) }
    }
    private func complete(_ result: Result<Void, Error>) {
        lock.lock()
        guard !finished, let continuation = continuation else { lock.unlock(); return }
        finished = true; self.continuation = nil
        let session = self.session; self.session = nil; task = nil
        lock.unlock()
        continuation.resume(with: result)
        session?.finishTasksAndInvalidate()
    }
}

enum WebDAVBackupClient {
    static func upload(_ request: URLRequest) async throws { try await WebDAVPutTransfer().start(request) }
    static func list(_ request: URLRequest, directory: URL) async throws -> [WebDAVRemoteBackup] {
        let data = try await WebDAVListTransfer().start(request)
        try Task.checkCancellation()
        let files = await Task.detached(priority: .utility) { WebDAVListingParser.parse(data, directory: directory) }.value
        try Task.checkCancellation()
        guard let files = files else { throw BackupFileReader.Failure.invalid }
        return files
    }
    static func downloadData(_ request: URLRequest) async throws -> Data {
        let transfer = BoundedDownload(maximum: Int64(WebDAVBackupPolicy.maximumBackupBytes)) { _, _ in }
        let (url, _) = try await transfer.start(request: request)
        defer { try? FileManager.default.removeItem(at: url) }
        try Task.checkCancellation()
        let data = try BoundedFileReader.read(url, maximum: WebDAVBackupPolicy.maximumBackupBytes)
        try Task.checkCancellation()
        return data
    }
    static func download(_ request: URLRequest) async throws -> LibraryBackup {
        let data = try await downloadData(request)
        let backup = try JSONDecoder().decode(LibraryBackup.self, from: data)
        guard backup.isValid() else { throw BackupFileReader.Failure.invalid }
        return backup
    }
}
