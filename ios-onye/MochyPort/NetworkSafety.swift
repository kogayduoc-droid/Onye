import Foundation

/// Không tự theo redirect cho các yêu cầu chứa token Subsonic.
/// AVPlayer có cơ chế mạng riêng; chính sách này chỉ áp dụng URLSession.
final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

func makeTokenSession(configuration: URLSessionConfiguration) -> URLSession {
    URLSession(configuration: configuration, delegate: NoRedirectDelegate(), delegateQueue: nil)
}
