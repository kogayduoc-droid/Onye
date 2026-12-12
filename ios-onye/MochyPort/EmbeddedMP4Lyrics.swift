import Foundation

/// Tìm atom metadata giới hạn, bỏ qua dữ liệu âm thanh bằng seek.
enum EmbeddedMP4Lyrics {
    static let maximumAtoms = 10_000
    enum Failure: Error { case invalid, unsupported, tooLarge, changed }
    private struct Atom { let body: UInt64; let end: UInt64 }

    static func read(_ url: URL) throws -> [EmbeddedLyricsCandidate] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        let before = try URL(fileURLWithPath: url.path).resourceValues(forKeys: keys)
        guard url.isFileURL, before.isRegularFile == true, before.isSymbolicLink != true,
              let fileSize = before.fileSize, fileSize >= 8, let modified = before.contentModificationDate else { throw Failure.invalid }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let total = UInt64(fileSize)
        var atoms = 0
        func readAt(_ offset: UInt64, _ count: Int) throws -> Data {
            guard count >= 0, offset <= total, UInt64(count) <= total - offset else { throw Failure.invalid }
            try file.seek(toOffset: offset)
            var data = Data()
            while data.count < count {
                guard let chunk = try file.read(upToCount: min(65_536, count - data.count)), !chunk.isEmpty else { throw Failure.invalid }
                data.append(chunk)
            }
            return data
        }
        func number(_ bytes: ArraySlice<UInt8>) -> UInt64 { bytes.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) } }
        func find(_ wanted: [UInt8], from: UInt64, end: UInt64) throws -> Atom? {
            guard from <= end, end <= total else { throw Failure.invalid }
            var pos = from
            while pos <= end && end - pos >= 8 {
                atoms += 1
                guard atoms <= maximumAtoms else { throw Failure.tooLarge }
                let head = Array(try readAt(pos, 8))
                let shortSize = number(head[0...3])
                let headerSize: UInt64 = shortSize == 1 ? 16 : 8
                guard end - pos >= headerSize else { throw Failure.invalid }
                let length: UInt64
                if shortSize == 1 { length = number(Array(try readAt(pos + 8, 8))[0...7]) }
                else if shortSize == 0 { length = end - pos }
                else { length = shortSize }
                guard length >= headerSize, length <= end - pos else { throw Failure.invalid }
                if Array(head[4...7]) == wanted { return Atom(body: pos + headerSize, end: pos + length) }
                pos += length
            }
            return nil
        }
        func type(_ text: String) -> [UInt8] { Array(text.utf8) }
        guard let moov = try find(type("moov"), from: 0, end: total) else { throw Failure.unsupported }
        let udta = try find(type("udta"), from: moov.body, end: moov.end)
        let parent = udta ?? moov
        guard let meta = try find(type("meta"), from: parent.body, end: parent.end) else { throw Failure.unsupported }
        guard meta.end - meta.body >= 4 else { throw Failure.invalid }
        // ISO meta có version/flags 4 byte; QuickTime có thể không có phần đó.
        let prefix = try readAt(meta.body, 4)
        // Version/flags = 0 ở ISO; nếu là tên/size atom QuickTime thì bắt đầu ngay tại body.
        let metadataStart = prefix == Data([0, 0, 0, 0]) ? meta.body + 4 : meta.body
        let ilst = try find(type("ilst"), from: metadataStart, end: meta.end)
        guard let list = ilst, let lyrics = try find([0xa9, 0x6c, 0x79, 0x72], from: list.body, end: list.end),
              let atom = try find(type("data"), from: lyrics.body, end: lyrics.end), atom.end - atom.body >= 8 else { return [] }
        let header = Array(try readAt(atom.body, 8))
        let kind = number(header[0...3]) & 0x00ff_ffff
        guard kind == 1 || kind == 2 else { throw Failure.unsupported }
        let contentLength = atom.end - atom.body - 8
        guard contentLength <= UInt64(LRCParser.maximumBytes) else { throw Failure.tooLarge }
        let raw = try readAt(atom.body + 8, Int(contentLength))
        let data: Data
        if kind == 2 {
            guard raw.count % 2 == 0 else { throw Failure.invalid }
            let encoding: String.Encoding = raw.starts(with: [0xff, 0xfe]) || raw.starts(with: [0xfe, 0xff]) ? .utf16 : .utf16BigEndian
            guard let text = String(data: raw, encoding: encoding) else { throw Failure.invalid }
            data = Data(text.utf8)
            guard data.count <= LRCParser.maximumBytes else { throw Failure.tooLarge }
        } else { data = raw }
        let after = try URL(fileURLWithPath: url.path).resourceValues(forKeys: keys)
        guard after.isRegularFile == true, after.isSymbolicLink != true, after.fileSize == fileSize, after.contentModificationDate == modified else { throw Failure.changed }
        guard let result = try? LyricsImport.prepareEmbedded(data) else { return [] }
        return [EmbeddedLyricsCandidate(id: 0, label: "M4A/MP4 · ©lyr · \(result.isTimed ? "LRC" : "lời thường")", result: result)]
    }
}
