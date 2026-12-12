import Foundation

struct ImportedLyrics {
    let storedText: String
    let lines: [LyricLine]
    let isTimed: Bool
}

enum LyricsImport {
    static let plainMarker = "ONYE_PLAIN_V1\n"
    enum Failure: Error { case unsupported, invalidText, noLyrics, coordination }

    static func plainLines(_ text: String) -> [LyricLine] {
        guard text.utf8.count <= LRCParser.maximumBytes else { return [] }
        let raw = text.components(separatedBy: .newlines)
        guard raw.count <= LRCParser.maximumLines,
              raw.allSatisfy({ $0.utf8.count <= LRCParser.maximumLineBytes }) else { return [] }
        return raw.enumerated().compactMap { index, line in
            let cleaned = line.trimmingCharacters(in: .whitespacesAndNewlines)
            return cleaned.isEmpty ? nil : LyricLine(id: index, time: 0, text: cleaned)
        }
    }

    static func prepare(_ data: Data, fileExtension: String) throws -> ImportedLyrics {
        guard data.count <= LRCParser.maximumBytes else { throw BoundedFileReader.Failure.tooLarge }
        guard let text = String(data: data, encoding: .utf8) else { throw Failure.invalidText }
        switch fileExtension.lowercased() {
        case "lrc":
            let lines = LRCParser.parse(text)
            guard !lines.isEmpty else { throw Failure.noLyrics }
            return ImportedLyrics(storedText: text, lines: lines, isTimed: true)
        case "txt":
            let content = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
            let stored = plainMarker + content
            guard stored.utf8.count <= LRCParser.maximumBytes else { throw BoundedFileReader.Failure.tooLarge }
            let lines = plainLines(content)
            guard !lines.isEmpty else { throw Failure.noLyrics }
            return ImportedLyrics(storedText: stored, lines: lines, isTimed: false)
        default: throw Failure.unsupported
        }
    }

    /// Tự nhận LRC chỉ khi mọi dòng khác rỗng đều là lời có mốc hoặc metadata quen thuộc.
    /// Nếu nội dung pha trộn, giữ nguyên ở dạng thường thay vì lặng lẽ ẩn dòng không có mốc.
    static func prepareEmbedded(_ data: Data) throws -> ImportedLyrics {
        guard data.count <= LRCParser.maximumBytes else { throw BoundedFileReader.Failure.tooLarge }
        guard let text = String(data: data, encoding: .utf8) else { throw Failure.invalidText }
        let content = text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
        let lines = content.components(separatedBy: .newlines)
        guard lines.count <= LRCParser.maximumLines,
              lines.allSatisfy({ $0.utf8.count <= LRCParser.maximumLineBytes }) else { throw Failure.noLyrics }
        let timestamp = try NSRegularExpression(pattern: #"[ \t]*\[\d{1,3}:(\d{1,2})(?:[\.:]\d{1,3})?\]"#)
        let metadata = try NSRegularExpression(pattern: #"(?i)^[ \t]*\[(?:ar|al|ti|au|by|re|ve|length|offset):[^\]\r\n]*\][ \t]*$"#)
        let allTimedOrMetadata = lines.allSatisfy { line in
            if line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
            let range = NSRange(location: 0, length: (line as NSString).length)
            if metadata.firstMatch(in: line, range: range) != nil { return true }
            let ns = line as NSString
            var cursor = 0
            var hasTimestamp = false
            while cursor < ns.length,
                  let match = timestamp.firstMatch(in: line, options: [.anchored], range: NSRange(location: cursor, length: ns.length - cursor)) {
                guard let seconds = Int(ns.substring(with: match.range(at: 1))), seconds < 60 else { return false }
                cursor = match.range.location + match.range.length
                hasTimestamp = true
            }
            return hasTimestamp && !ns.substring(from: cursor).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if allTimedOrMetadata, let synced = try? prepare(data, fileExtension: "lrc") { return synced }
        return try prepare(data, fileExtension: "txt")
    }

    static func read(_ url: URL) throws -> ImportedLyrics {
        let permitted = url.startAccessingSecurityScopedResource()
        defer { if permitted { url.stopAccessingSecurityScopedResource() } }
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var error: NSError?
        var result: Result<Data, Error>?
        coordinator.coordinate(readingItemAt: url, options: [], error: &error) { readable in
            result = Result { try BoundedFileReader.read(readable, maximum: LRCParser.maximumBytes) }
        }
        if let error = error { throw error }
        guard let result = result else { throw Failure.coordination }
        return try prepare(result.get(), fileExtension: url.pathExtension)
    }
}
