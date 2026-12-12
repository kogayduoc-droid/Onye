import Foundation

struct AudioLibraryEntry {
    let url: URL
    let createdAt: Date?
}

struct AudioLibraryProbe {
    let isRegularFile: Bool?
    let isSymbolicLink: Bool?
    let createdAt: Date?
}

enum AudioLibraryScan {
    enum Failure: LocalizedError {
        case unreadableCandidate
        var errorDescription: String? {
            switch self {
            case .unreadableCandidate:
                return "Không thể đọc trạng thái một tệp âm thanh. Giữ danh sách cũ; hãy kiểm tra quyền truy cập và thử làm mới lại."
            }
        }
    }

    private static func probe(_ url: URL) throws -> AudioLibraryProbe {
        // Không dùng resource values đã được cache trong URL từ lần quét trước.
        let fresh = URL(fileURLWithPath: url.path)
        let values = try fresh.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .creationDateKey])
        return AudioLibraryProbe(isRegularFile: values.isRegularFile, isSymbolicLink: values.isSymbolicLink, createdAt: values.creationDate)
    }
    /// Kiểm tra lại bài tại thời điểm thao tác; không chứng minh nội dung tệp không thay đổi.
    static func isAvailable(_ candidate: URL, in folder: URL) -> Bool {
        guard candidate.isFileURL, !candidate.lastPathComponent.hasPrefix("."), OpenAudioPolicy.accepts(candidate) else { return false }
        let expected = folder.appendingPathComponent(candidate.lastPathComponent, isDirectory: false).standardizedFileURL
        guard expected == candidate.standardizedFileURL,
              let values = try? URL(fileURLWithPath: expected.path).resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isRegularFile == true, values.isSymbolicLink != true else { return false }
        return true
    }

    /// Giữ tham chiếu khi bất kỳ mục nào cùng tên có thể đã xuất hiện, kể cả liên kết/thư mục.
    /// Gộp hoa thường và Unicode chuẩn để ưu tiên giữ nhầm hơn là gỡ nhầm.
    static func conservativelyPresent(_ ids: Set<String>, in folder: URL) throws -> Set<String> {
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        func key(_ name: String) -> String { name.precomposedStringWithCanonicalMapping.lowercased() }
        let keys = Set(names.map(key))
        return Set(ids.filter { keys.contains(key($0)) })
    }

    /// Quét một cấp; nếu một ứng viên audio không xác định được loại, từ chối cả kết quả
    /// thay vì công bố danh sách thiếu như thể đã quét đầy đủ. Không sửa tệp.
    static func entries(in folder: URL) throws -> [AudioLibraryEntry] {
        try entries(in: folder, probe: probe)
    }

    /// Probe được truyền riêng để kiểm thử lỗi metadata mà không phụ thuộc quyền filesystem.
    static func entries(in folder: URL, probe: (URL) throws -> AudioLibraryProbe) throws -> [AudioLibraryEntry] {
        let urls = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        var entries: [AudioLibraryEntry] = []
        for url in urls {
            guard !url.lastPathComponent.hasPrefix("."), OpenAudioPolicy.accepts(url) else { continue }
            let values: AudioLibraryProbe
            do { values = try probe(url) } catch { throw Failure.unreadableCandidate }
            if values.isSymbolicLink == true { continue }
            guard let regular = values.isRegularFile else { throw Failure.unreadableCandidate }
            guard regular else { continue }
            entries.append(AudioLibraryEntry(url: url, createdAt: values.createdAt))
        }
        return entries
    }
}
