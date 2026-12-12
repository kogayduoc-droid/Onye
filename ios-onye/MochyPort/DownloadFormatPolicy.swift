import Foundation

enum DownloadFormatPolicy {
    private static let types: [String: String] = [
        "audio/mpeg": "mp3", "audio/mp3": "mp3", "audio/flac": "flac", "audio/x-flac": "flac",
        "audio/mp4": "m4a", "audio/x-m4a": "m4a", "audio/aac": "aac",
        "audio/wav": "wav", "audio/x-wav": "wav", "audio/aiff": "aiff"
    ]
    private static let extensions = Set(["mp3", "flac", "m4a", "aac", "wav", "aiff"])

    /// Chỉ dùng đuôi gốc khi máy chủ trả kiểu nhị phân chung hoặc không có MIME.
    static func fileExtension(mime: String?, originalExtension: String?, allowFallback: Bool) -> String? {
        let normalized = mime?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let normalized = normalized, let ext = types[normalized] { return ext }
        guard allowFallback, normalized == nil || normalized == "application/octet-stream",
              let ext = originalExtension?.lowercased(), extensions.contains(ext) else { return nil }
        return ext
    }
}
