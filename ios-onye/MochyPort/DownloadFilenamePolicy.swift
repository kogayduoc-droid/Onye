import Foundation

/// Tên tệp tải về độc lập với dữ liệu tùy ý từ máy chủ, không tạo đường dẫn.
enum DownloadFilenamePolicy {
    static func make(title: String, fileExtension: String, identifier: UUID) -> String? {
        let allowedExtensions = Set(["mp3", "flac", "m4a", "aac", "wav", "aiff"])
        let ext = fileExtension.lowercased()
        guard allowedExtensions.contains(ext) else { return nil }
        let forbidden = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/\\:"))
        let clean = title.components(separatedBy: forbidden).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let requested = clean.isEmpty || clean == "." || clean == ".." ? "Bài hát" : clean
        let suffix = "-" + identifier.uuidString + "." + ext
        let budget = 255 - suffix.utf8.count
        var base = ""
        for character in requested {
            let next = String(character)
            if base.utf8.count + next.utf8.count > budget { break }
            base += next
        }
        base = base.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.isEmpty { base = "Bài hát" }
        // Tránh tên ẩn và tiền tố tệp tạm .import- của thư viện.
        if base.hasPrefix(".") { base.removeFirst(); base = "_" + base }
        return base + suffix
    }
}
