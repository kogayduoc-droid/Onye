import Foundation

/// Lấy phản hồi HTTPS có giới hạn qua tệp tạm; không theo redirect và không ghi URL vào lỗi.
enum BoundedHTTPData {
    enum Failure: Error { case invalidURL }

    static func get(_ url: URL, maximum: Int) async throws -> Data {
        guard url.scheme?.lowercased() == "https", maximum > 0, maximum < Int.max else {
            throw Failure.invalidURL
        }
        let transfer = BoundedDownload(maximum: Int64(maximum)) { _, _ in }
        let (temporary, _) = try await transfer.start(url: url)
        defer { try? FileManager.default.removeItem(at: temporary) }
        try Task.checkCancellation()
        let data = try BoundedFileReader.read(temporary, maximum: maximum)
        try Task.checkCancellation()
        return data
    }
}
