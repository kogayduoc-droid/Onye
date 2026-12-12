import Foundation

struct LocalBookmarkEditUndo {
    let id: String
    let original: Double
    let expected: Double
    var invalidated = false
}

enum LocalBookmarkEditOutcome { case saved, unchanged, stale, invalid, encodingFailed }

enum LocalBookmarkEditing {
    static func proposed(id: String, original: Double, newPosition: Double, current: [String: Double]) -> [String: Double]? {
        guard current[id] == original, LocalBookmarks.isPositionValid(original),
              LocalBookmarks.valid(current) else { return nil }
        return LocalBookmarks.setting(id: id, seconds: newPosition, in: current)
    }
    static func restored(_ undo: LocalBookmarkEditUndo, current: [String: Double]) -> [String: Double]? {
        guard !undo.invalidated, current[undo.id] == undo.expected, LocalBookmarks.valid(current) else { return nil }
        return LocalBookmarks.setting(id: undo.id, seconds: undo.original, in: current)
    }
}

enum LocalBookmarkReport {
    static let maximumBytes = 10_000_000
    static func csv(bookmarks: [String: Double], available: Set<String>, date: Date = Date()) -> Data? {
        guard LocalBookmarks.valid(bookmarks) else { return nil }
        let time = ISO8601DateFormatter().string(from: date)
        var data = Data([0xef, 0xbb, 0xbf])
        data.append(Data("ten_tep,vi_tri_giay,co_trong_thu_vien,chup_luc_utc\r\n".utf8))
        for id in bookmarks.keys.sorted() {
            guard let position = bookmarks[id] else { return nil }
            // Locale cố định; giữ đủ độ chính xác Double, không cắt còn mili giây.
            let seconds = String(position)
            let line = Data(([id, seconds, available.contains(id) ? "yes" : "no", time].map(ListeningReport.cell).joined(separator: ",") + "\r\n").utf8)
            guard line.count <= maximumBytes - data.count else { return nil }
            data.append(line)
        }
        return data
    }
}
