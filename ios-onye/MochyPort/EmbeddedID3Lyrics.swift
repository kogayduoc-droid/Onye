import Foundation

struct EmbeddedLyricsCandidate: Identifiable {
    let id: Int
    let label: String
    let result: ImportedLyrics
}

enum EmbeddedID3Lyrics {
    static let maximumTag = 2_000_000
    static let maximumCandidates = 8
    enum Failure: Error { case unsupported, invalid, tooLarge, changed }

    private static func syncsafe(_ bytes: ArraySlice<UInt8>) -> Int? {
        guard bytes.count == 4, bytes.allSatisfy({ $0 < 128 }) else { return nil }
        return bytes.reduce(0) { ($0 << 7) | Int($1) }
    }
    private static func bigEndian(_ bytes: ArraySlice<UInt8>) -> Int? {
        guard bytes.count == 4 else { return nil }
        return bytes.reduce(0) { ($0 << 8) | Int($1) }
    }
    static func tagLength(_ header: Data) throws -> Int {
        let bytes = Array(header)
        guard bytes.count == 10, bytes[0...2].elementsEqual([73, 68, 51]), (2...4).contains(bytes[3]) else { throw Failure.unsupported }
        // Footer v2.4 vẫn chưa xử lý; kích thước đọc là kích thước dữ liệu trên đĩa.
        guard !(bytes[3] == 4 && bytes[5] & 0x10 != 0), !(bytes[3] == 2 && bytes[5] & 0x40 != 0),
              let size = syncsafe(bytes[6...9]) else { throw Failure.unsupported }
        guard size <= maximumTag else { throw Failure.tooLarge }
        return size
    }

    static func parse(header: Data, tag: Data) throws -> [EmbeddedLyricsCandidate] {
        let size = try tagLength(header)
        guard tag.count == size else { throw Failure.invalid }
        let h = Array(header), version = h[3]
        let bytes = version <= 3 && h[5] & 0x80 != 0 ? deUnsynchronise(Array(tag)) : Array(tag)
        var offset = 0
        if version >= 3 && h[5] & 0x40 != 0 {
            guard bytes.count >= 4 else { throw Failure.invalid }
            let extended = version == 4 ? syncsafe(bytes[0...3]) : bigEndian(bytes[0...3])
            guard let length = extended, length >= (version == 4 ? 4 : 0) else { throw Failure.invalid }
            offset = version == 4 ? length : length + 4
            guard offset <= bytes.count else { throw Failure.invalid }
        }
        var results: [EmbeddedLyricsCandidate] = []
        var frames = 0
        let frameHeader = version == 2 ? 6 : 10
        while offset + frameHeader <= bytes.count && frames < 10_000 && results.count < maximumCandidates {
            if bytes[offset] == 0 { break }
            let keyLength = version == 2 ? 3 : 4
            let keyBytes = bytes[offset..<(offset + keyLength)]
            guard keyBytes.allSatisfy({ (65...90).contains($0) || (48...57).contains($0) }),
                  let rawKey = String(bytes: keyBytes, encoding: .ascii) else { throw Failure.invalid }
            let key: String
            switch rawKey {
            case "ULT": key = "USLT"
            case "TXX": key = "TXXX"
            case "SLT": key = "SYLT"
            default: key = rawKey
            }
            let length: Int?
            if version == 2 {
                length = (Int(bytes[offset + 3]) << 16) | (Int(bytes[offset + 4]) << 8) | Int(bytes[offset + 5])
            } else {
                length = version == 4 ? syncsafe(bytes[(offset + 4)...(offset + 7)]) : bigEndian(bytes[(offset + 4)...(offset + 7)])
            }
            guard let count = length, count > 0, count <= bytes.count - offset - frameHeader else { throw Failure.invalid }
            let flags = version == 2 ? UInt8(0) : bytes[offset + 9]
            let begin = offset + frameHeader
            let rawBody = Array(bytes[begin..<(begin + count)])
            offset = begin + count; frames += 1
            // Bỏ frame nén, mã hóa, grouping, DLI hoặc cờ không biết; v2.4 chỉ nhận cờ unsync.
            guard (flags == 0 || (version == 4 && flags == 0x02)), key == "USLT" || key == "TXXX" || key == "SYLT" else { continue }
            let body = version == 4 && (h[5] & 0x80 != 0 || flags & 0x02 != 0) ? deUnsynchronise(rawBody) : rawBody
            let candidate = key == "SYLT" ? decodeSyncedFrame(body, index: results.count) : decodeFrame(key: key, body: body, index: results.count)
            guard let candidate = candidate else { continue }
            results.append(candidate)
        }
        return results
    }

    static func deUnsynchronise(_ bytes: [UInt8]) -> [UInt8] {
        var result: [UInt8] = []
        result.reserveCapacity(bytes.count)
        var index = 0
        while index < bytes.count {
            let value = bytes[index]
            result.append(value)
            index += 1
            if value == 0xff, index < bytes.count, bytes[index] == 0 { index += 1 }
        }
        return result
    }

    private static func decodeFrame(key: String, body: [UInt8], index: Int) -> EmbeddedLyricsCandidate? {
        let prefix = key == "USLT" ? 4 : 1
        guard body.count > prefix, (0...3).contains(body[0]) else { return nil }
        let encoding = body[0]
        let start = prefix
        let width = encoding == 1 || encoding == 2 ? 2 : 1
        var end = start
        while end + width <= body.count {
            if body[end] == 0 && (width == 1 || body[end + 1] == 0) { break }
            end += width
        }
        guard end + width <= body.count else { return nil }
        let desc = Array(body[start..<end])
        let payload = Array(body[(end + width)...])
        let little: Bool? = desc.starts(with: [0xff, 0xfe]) ? true : (desc.starts(with: [0xfe, 0xff]) ? false : nil)
        guard let descriptor = decode(desc, encoding: encoding, little: little),
              let content = decode(payload, encoding: encoding, little: little), !content.isEmpty else { return nil }
        if key == "TXXX" {
            let normalized = descriptor.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard ["LYRICS", "UNSYNCEDLYRICS", "UNSYNCED LYRICS"].contains(normalized) else { return nil }
        }
        let data = Data(content.utf8)
        let prepared = try? LyricsImport.prepareEmbedded(data)
        guard let result = prepared else { return nil }
        let language = key == "USLT" ? String(bytes: body[1...3], encoding: .ascii) ?? "?" : "tag"
        let safeLanguage = language.unicodeScalars.allSatisfy { CharacterSet.letters.contains($0) } ? language : "?"
        return EmbeddedLyricsCandidate(id: index, label: "\(key) · \(safeLanguage) · \(result.isTimed ? "LRC" : "lời thường")", result: result)
    }

    /// Chỉ lời SYLT định thời mili giây, mỗi đoạn thành một hay nhiều dòng LRC cùng mốc.
    private static func decodeSyncedFrame(_ body: [UInt8], index: Int) -> EmbeddedLyricsCandidate? {
        guard body.count >= 7, (0...3).contains(body[0]), body[4] == 2, body[5] == 1 else { return nil }
        let encoding = body[0]
        let width = encoding == 1 || encoding == 2 ? 2 : 1
        func terminator(from start: Int) -> Int? {
            var pos = start
            while pos + width <= body.count {
                if body[pos] == 0 && (width == 1 || body[pos + 1] == 0) { return pos }
                pos += width
            }
            return nil
        }
        guard let end = terminator(from: 6) else { return nil }
        let descriptor = Array(body[6..<end])
        var little: Bool? = descriptor.starts(with: [0xff, 0xfe]) ? true : (descriptor.starts(with: [0xfe, 0xff]) ? false : nil)
        var pos = end + width
        var lines: [String] = []
        var previous: UInt64 = 0
        var entries = 0
        while pos < body.count {
            guard let textEnd = terminator(from: pos), textEnd + width <= body.count,
                  body.count - (textEnd + width) >= 4, entries < LRCParser.maximumLines else { return nil }
            let chunk = Array(body[pos..<textEnd])
            if chunk.starts(with: [0xff, 0xfe]) { little = true }
            if chunk.starts(with: [0xfe, 0xff]) { little = false }
            guard let text = decode(chunk, encoding: encoding, little: little) else { return nil }
            let timestampStart = textEnd + width
            let time = body[timestampStart..<(timestampStart + 4)].reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
            guard time <= 59_999_999, entries == 0 || time >= previous else { return nil }
            previous = time; entries += 1
            pos = timestampStart + 4
            for line in text.components(separatedBy: .newlines) {
                let clean = line.trimmingCharacters(in: .whitespaces)
                guard !clean.isEmpty else { continue }
                // Không chuyển khi có thẻ thời gian lồng trong nội dung vì parser LRC có thể hiểu sai.
                guard !clean.hasPrefix("["), !clean.contains("<"), lines.count < LRCParser.maximumLines else { return nil }
                let tag = String(format: "[%02llu:%02llu.%03llu]", time / 60_000, (time / 1_000) % 60, time % 1_000)
                lines.append(tag + clean)
            }
        }
        guard !lines.isEmpty, let imported = try? LyricsImport.prepare(Data(lines.joined(separator: "\n").utf8), fileExtension: "lrc") else { return nil }
        let language = String(bytes: body[1...3], encoding: .ascii) ?? "?"
        let safe = language.unicodeScalars.allSatisfy { CharacterSet.letters.contains($0) } ? language : "?"
        return EmbeddedLyricsCandidate(id: index, label: "SYLT · \(safe) · LRC", result: imported)
    }

    private static func decode(_ bytes: [UInt8], encoding: UInt8, little: Bool?) -> String? {
        if bytes.isEmpty { return "" }
        let data = Data(bytes)
        let text: String?
        switch encoding {
        case 0: text = String(data: data, encoding: .isoLatin1)
        case 3: text = String(data: data, encoding: .utf8)
        case 2: text = String(data: data, encoding: .utf16BigEndian)
        case 1:
            if bytes.starts(with: [0xff, 0xfe]) || bytes.starts(with: [0xfe, 0xff]) { text = String(data: data, encoding: .utf16) }
            else if let little = little { text = String(data: data, encoding: little ? .utf16LittleEndian : .utf16BigEndian) }
            else { return nil }
        default: return nil
        }
        return text?.trimmingCharacters(in: CharacterSet(charactersIn: "\0\u{FEFF}"))
    }

    static func read(_ url: URL) throws -> [EmbeddedLyricsCandidate] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        let before = try URL(fileURLWithPath: url.path).resourceValues(forKeys: keys)
        guard url.isFileURL, before.isRegularFile == true, before.isSymbolicLink != true,
              let size = before.fileSize, let modified = before.contentModificationDate else { throw Failure.invalid }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        func readExact(_ count: Int) throws -> Data {
            var data = Data()
            while data.count < count {
                guard let chunk = try file.read(upToCount: min(65_536, count - data.count)), !chunk.isEmpty else { throw Failure.invalid }
                data.append(chunk)
            }
            return data
        }
        let header = try readExact(10)
        let length = try tagLength(header)
        let tag = try readExact(length)
        let after = try URL(fileURLWithPath: url.path).resourceValues(forKeys: keys)
        guard after.isRegularFile == true, after.isSymbolicLink != true, after.fileSize == size, after.contentModificationDate == modified else { throw Failure.changed }
        return try parse(header: header, tag: tag)
    }
}
