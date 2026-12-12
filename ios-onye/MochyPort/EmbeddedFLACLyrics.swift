import Foundation

enum EmbeddedFLACLyrics {
    static let maximumCommentBlock = 2_000_000
    static let maximumMetadataBytes: UInt64 = 64_000_000
    static let maximumBlocks = 128
    static let maximumComments = 10_000
    enum Failure: Error { case unsupported, invalid, tooLarge, changed }

    enum CommentSuffix { case none, opusPadding, vorbisFraming }
    static func parseComments(_ data: Data, suffix: CommentSuffix = .none, source: String = "FLAC") throws -> [EmbeddedLyricsCandidate] {
        guard data.count <= maximumCommentBlock else { throw Failure.tooLarge }
        let bytes = Array(data)
        var position = 0
        func uint32() throws -> Int {
            guard position <= bytes.count, bytes.count - position >= 4 else { throw Failure.invalid }
            let n = Int(bytes[position]) | (Int(bytes[position + 1]) << 8) | (Int(bytes[position + 2]) << 16) | (Int(bytes[position + 3]) << 24)
            position += 4
            return n
        }
        func readBytes(_ length: Int) throws -> [UInt8] {
            guard length >= 0, position <= bytes.count, length <= bytes.count - position else { throw Failure.invalid }
            let result = Array(bytes[position..<(position + length)])
            position += length
            return result
        }
        let vendorLength = try uint32()
        _ = try readBytes(vendorLength)
        let count = try uint32()
        guard count <= maximumComments else { throw Failure.tooLarge }
        var results: [EmbeddedLyricsCandidate] = []
        for _ in 0..<count {
            let length = try uint32()
            let content = try readBytes(length)
            guard let equal = content.firstIndex(of: 61), equal > 0,
                  let key = String(bytes: content[..<equal], encoding: .ascii)?.uppercased(),
                  ["LYRICS", "UNSYNCEDLYRICS", "UNSYNCED LYRICS", "SYNCEDLYRICS", "SYNCED LYRICS"].contains(key),
                  results.count < EmbeddedID3Lyrics.maximumCandidates else { continue }
            let value = Data(content[(equal + 1)...])
            let prepared = try? LyricsImport.prepareEmbedded(value)
            if let result = prepared {
                results.append(EmbeddedLyricsCandidate(id: results.count, label: "\(source) · \(key) · \(result.isTimed ? "LRC" : "lời thường")", result: result))
            }
        }
        switch suffix {
        case .none: guard position == bytes.count else { throw Failure.invalid }
        case .opusPadding: break
        case .vorbisFraming: guard position + 1 == bytes.count, bytes[position] & 1 == 1 else { throw Failure.invalid }
        }
        return results
    }

    static func read(_ url: URL, startOffset: UInt64 = 0) throws -> [EmbeddedLyricsCandidate] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        let before = try URL(fileURLWithPath: url.path).resourceValues(forKeys: keys)
        guard url.isFileURL, before.isRegularFile == true, before.isSymbolicLink != true,
              let size = before.fileSize, size >= 4, startOffset <= UInt64(size - 4),
              startOffset <= UInt64(EmbeddedID3Lyrics.maximumTag + 10), let modified = before.contentModificationDate else { throw Failure.invalid }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        try file.seek(toOffset: startOffset)
        func readExact(_ count: Int) throws -> Data {
            var data = Data()
            while data.count < count {
                guard let chunk = try file.read(upToCount: min(65_536, count - data.count)), !chunk.isEmpty else { throw Failure.invalid }
                data.append(chunk)
            }
            return data
        }
        guard try readExact(4) == Data([102, 76, 97, 67]) else { throw Failure.unsupported }
        var cursor: UInt64 = startOffset + 4
        var results: [EmbeddedLyricsCandidate] = []
        var ended = false
        for _ in 0..<maximumBlocks {
            guard cursor <= UInt64(size), UInt64(size) - cursor >= 4 else { throw Failure.invalid }
            let header = Array(try readExact(4)); cursor += 4
            let blockType = header[0] & 0x7f
            let length = (Int(header[1]) << 16) | (Int(header[2]) << 8) | Int(header[3])
            guard UInt64(length) <= UInt64(size) - cursor else { throw Failure.invalid }
            guard cursor - startOffset + UInt64(length) <= maximumMetadataBytes else { throw Failure.tooLarge }
            if blockType == 4 {
                guard length <= maximumCommentBlock else { throw Failure.tooLarge }
                let comments = try parseComments(readExact(length))
                for item in comments where results.count < EmbeddedID3Lyrics.maximumCandidates {
                    results.append(EmbeddedLyricsCandidate(id: results.count, label: item.label, result: item.result))
                }
            } else {
                try file.seek(toOffset: cursor + UInt64(length))
            }
            cursor += UInt64(length)
            if header[0] & 0x80 != 0 { ended = true; break }
        }
        guard ended else { throw Failure.tooLarge }
        let after = try URL(fileURLWithPath: url.path).resourceValues(forKeys: keys)
        guard after.isRegularFile == true, after.isSymbolicLink != true, after.fileSize == size, after.contentModificationDate == modified else { throw Failure.changed }
        return results
    }
}

enum EmbeddedLyricsReader {
    static func read(_ url: URL) throws -> [EmbeddedLyricsCandidate] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]
        let values = try URL(fileURLWithPath: url.path).resourceValues(forKeys: keys)
        guard url.isFileURL, values.isRegularFile == true, values.isSymbolicLink != true else { throw EmbeddedID3Lyrics.Failure.invalid }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let head = try file.read(upToCount: 4) ?? Data()
        if head == Data([102, 76, 97, 67]) { return try EmbeddedFLACLyrics.read(url) }
        if head == Data([79, 103, 103, 83]) { return try EmbeddedOggLyrics.read(url) }
        if head == Data("RIFF".utf8) || head == Data("FORM".utf8) { return try EmbeddedChunkedLyrics.read(url) }
        if !head.starts(with: Data([73, 68, 51])) {
            try file.seek(toOffset: 4)
            if try file.read(upToCount: 4) == Data("ftyp".utf8) { return try EmbeddedMP4Lyrics.read(url) }
            throw EmbeddedID3Lyrics.Failure.unsupported
        }
        let id3 = try EmbeddedID3Lyrics.read(url)
        guard id3.isEmpty else { return id3 }
        try file.seek(toOffset: 0)
        guard let header = try file.read(upToCount: 10), header.count == 10,
              let length = try? EmbeddedID3Lyrics.tagLength(header) else { return id3 }
        let offset = UInt64(10 + length)
        try file.seek(toOffset: offset)
        if try file.read(upToCount: 4) == Data([102, 76, 97, 67]) {
            return try EmbeddedFLACLyrics.read(url, startOffset: offset)
        }
        return id3
    }
}
