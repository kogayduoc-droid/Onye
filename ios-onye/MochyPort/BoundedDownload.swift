import Foundation

enum DownloadLimits {
    static func exceeds(written: Int64, expected: Int64, maximum: Int64) -> Bool {
        written > maximum || expected > maximum
    }
}

struct DownloadProgressGate {
    private var lastUpdate: TimeInterval?
    mutating func shouldReport(now: TimeInterval, written: Int64, expected: Int64) -> Bool {
        guard now.isFinite, now >= 0, written >= 0 else { return false }
        let finished = expected > 0 && written >= expected
        if !finished, let last = lastUpdate, now >= last, now - last < 0.2 { return false }
        lastUpdate = now
        return true
    }
}

/// Download có giới hạn, không tự theo redirect vì URL có thể chứa token.
/// URL tạm trả về được chuyển khỏi vị trí callback trước khi delegate kết thúc.
final class BoundedDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let maximum: Int64
    private let wifiOnly: Bool
    private let progress: (Int64, Int64) -> Void
    private let lock = NSLock()
    private var continuation: CheckedContinuation<(URL, HTTPURLResponse), Error>?
    private var session: URLSession?
    private var task: URLSessionDownloadTask?
    private var cancelled = false
    private var started = false
    private var finished = false
    private var progressGate = DownloadProgressGate()

    enum Failure: Error { case cancelled, tooLarge, invalidResponse, io, alreadyStarted, invalidRequest }

    init(maximum: Int64, wifiOnly: Bool = false, progress: @escaping (Int64, Int64) -> Void) {
        self.maximum = maximum
        self.wifiOnly = wifiOnly
        self.progress = progress
    }

    func start(url: URL) async throws -> (URL, HTTPURLResponse) {
        try await start(request: URLRequest(url: url))
    }

    func start(request: URLRequest) async throws -> (URL, HTTPURLResponse) {
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock()
                guard !started else {
                    lock.unlock()
                    continuation.resume(throwing: Failure.alreadyStarted)
                    return
                }
                started = true
                guard maximum > 0, let url = request.url, url.scheme?.lowercased() == "https", url.host != nil,
                      (request.httpMethod ?? "GET") == "GET", request.httpBody == nil else {
                    lock.unlock()
                    continuation.resume(throwing: Failure.invalidRequest)
                    return
                }
                if cancelled {
                    lock.unlock()
                    continuation.resume(throwing: Failure.cancelled)
                    return
                }
                self.continuation = continuation
                let configuration = URLSessionConfiguration.ephemeral
                configuration.timeoutIntervalForRequest = 30
                if wifiOnly {
                    configuration.allowsCellularAccess = false
                    configuration.allowsExpensiveNetworkAccess = false
                }
                configuration.urlCredentialStorage = nil
                configuration.httpCookieStorage = nil
                configuration.urlCache = nil
                let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
                self.session = session
                let task = session.downloadTask(with: request)
                self.task = task
                lock.unlock()
                task.resume()
            }
        }, onCancel: { self.cancel() })
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let active = task
        lock.unlock()
        active?.cancel()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        if DownloadLimits.exceeds(written: totalBytesWritten, expected: totalBytesExpectedToWrite, maximum: maximum) {
            downloadTask.cancel()
            complete(.failure(Failure.tooLarge))
            return
        }
        lock.lock()
        let shouldReport = !finished && !cancelled && progressGate.shouldReport(now: ProcessInfo.processInfo.systemUptime,
            written: totalBytesWritten, expected: totalBytesExpectedToWrite)
        lock.unlock()
        if shouldReport { progress(totalBytesWritten, totalBytesExpectedToWrite) }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        guard let response = downloadTask.response as? HTTPURLResponse,
              (200...299).contains(response.statusCode) else { complete(.failure(Failure.invalidResponse)); return }
        do {
            let values = try location.resourceValues(forKeys: [.fileSizeKey])
            guard let size = values.fileSize, size > 0, Int64(size) <= maximum else {
                complete(.failure(Failure.tooLarge)); return
            }
            let target = FileManager.default.temporaryDirectory.appendingPathComponent("onye-download-" + UUID().uuidString)
            try FileManager.default.moveItem(at: location, to: target)
            if !complete(.success((target, response))) { try? FileManager.default.removeItem(at: target) }
        } catch {
            complete(.failure(Failure.io))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error { complete(.failure(error)) }
        else { complete(.failure(Failure.invalidResponse)) }
    }

    @discardableResult private func complete(_ result: Result<(URL, HTTPURLResponse), Error>) -> Bool {
        lock.lock()
        guard !finished, let continuation = continuation else { lock.unlock(); return false }
        finished = true
        self.continuation = nil
        let activeSession = session
        let shouldCancel = cancelled
        task = nil
        session = nil
        lock.unlock()
        if shouldCancel { continuation.resume(throwing: Failure.cancelled) }
        else { continuation.resume(with: result) }
        activeSession?.finishTasksAndInvalidate()
        return !shouldCancel
    }
}
