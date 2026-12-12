import Foundation

struct WebDAVControlResponse {
    let status: Int
    let etag: String?
}

/// HEAD, MKCOL và DELETE thủ công: không redirect, không cache và không giữ body phản hồi.
final class WebDAVControlTransfer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    enum Failure: Error { case invalid, network, tooLarge, cancelled }
    private let lock = NSLock()
    private var continuation: CheckedContinuation<WebDAVControlResponse, Error>?
    private var session: URLSession?
    private var task: URLSessionDataTask?
    private var response: WebDAVControlResponse?
    private var bytes = 0
    private var started = false
    private var cancelled = false
    private var finished = false

    func start(_ request: URLRequest) async throws -> WebDAVControlResponse {
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock()
                let method = request.httpMethod ?? ""
                guard !started, let url = request.url, url.scheme?.lowercased() == "https", url.host != nil,
                      ["HEAD", "MKCOL", "DELETE"].contains(method), request.httpBody == nil,
                      (method != "DELETE" || WebDAVMutationPolicy.strongETag(request.value(forHTTPHeaderField: "If-Match")) != nil) else {
                    lock.unlock(); continuation.resume(throwing: Failure.invalid); return
                }
                started = true
                if cancelled { lock.unlock(); continuation.resume(throwing: Failure.cancelled); return }
                self.continuation = continuation
                let config = URLSessionConfiguration.ephemeral
                config.timeoutIntervalForRequest = 30; config.timeoutIntervalForResource = 120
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
        guard let http = response as? HTTPURLResponse else { completionHandler(.cancel); complete(.failure(Failure.network)); return }
        // HEAD trả Content-Length của tệp, không phải body; giới hạn body nhận thực tế bên dưới.
        if dataTask.originalRequest?.httpMethod != "HEAD" && response.expectedContentLength > Int64(WebDAVBackupPolicy.maximumResponseBytes) {
            completionHandler(.cancel); complete(.failure(Failure.tooLarge)); return
        }
        let info = WebDAVControlResponse(status: http.statusCode, etag: WebDAVMutationPolicy.strongETag(http.value(forHTTPHeaderField: "ETag")))
        lock.lock(); self.response = info; lock.unlock(); completionHandler(.allow)
    }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock()
        let tooLarge = data.count > WebDAVBackupPolicy.maximumResponseBytes - bytes
        if !tooLarge { bytes += data.count }
        lock.unlock()
        if tooLarge { dataTask.cancel(); complete(.failure(Failure.tooLarge)) }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock(); let info = response; let wasCancelled = cancelled; lock.unlock()
        if wasCancelled { complete(.failure(Failure.cancelled)); return }
        if error != nil { complete(.failure(Failure.network)); return }
        guard let result = info else { complete(.failure(Failure.network)); return }
        complete(.success(result))
    }
    private func complete(_ result: Result<WebDAVControlResponse, Error>) {
        lock.lock()
        guard !finished, let continuation = continuation else { lock.unlock(); return }
        finished = true; self.continuation = nil
        let session = self.session; self.session = nil; task = nil
        lock.unlock(); continuation.resume(with: result); session?.finishTasksAndInvalidate()
    }
}
