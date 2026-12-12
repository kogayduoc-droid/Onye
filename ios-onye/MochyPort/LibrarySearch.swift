import Foundation

enum LibrarySearch {
    /// Tìm không phân biệt chữ hoa/dấu; tiếng Việt cần xử lý riêng đ/Đ.
    static func normalized(_ input: String) -> String {
        input.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "vi_VN"))
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "d")
    }

    static func matchesTrack(needle: String, title: String, artist: String, album: String,
                             genre: String?, filename: String?) -> Bool {
        matches(needle: needle, fields: [title, artist, album, genre ?? "", filename ?? ""])
    }

    static func matches(needle: String, fields: [String]) -> Bool {
        needle.isEmpty || fields.contains { normalized($0).contains(needle) }
    }
}
