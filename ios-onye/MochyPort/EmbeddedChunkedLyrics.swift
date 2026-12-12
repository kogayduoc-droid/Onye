import Foundation

/// ID3 trong chunk WAV/AIFF; không đọc hoặc giải mã dữ liệu âm thanh.
enum EmbeddedChunkedLyrics {
    static let maximumChunks = 10_000
    enum Failure: Error { case invalid, unsupported, tooLarge, changed }

    static func read(_ url: URL) throws -> [EmbeddedLyricsCandidate] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        let before = try URL(fileURLWithPath: url.path).resourceValues(forKeys: keys)
        guard url.isFileURL, before.isRegularFile == true, before.isSymbolicLink != true,
              let size = before.fileSize, size >= 12, let modified = before.contentModificationDate else { throw Failure.invalid }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let total = UInt64(size)
        func readAt(_ offset: UInt64, _ count: Int) throws -> Data {
            guard count >= 0, offset <= total, UInt64(count) <= total - offset else { throw Failure.invalid }
            try file.seek(toOffset: offset)
            var result = Data()
            while result.count < count {
                guard let chunk = try file.read(upToCount: min(65_536, count - result.count)), !chunk.isEmpty else { throw Failure.invalid }
                result.append(chunk)
            }
            return result
        }
        let head = Array(try readAt(0, 12))
        let wave = Array(head[0..<4]) == Array("RIFF".utf8) && Array(head[8..<12]) == Array("WAVE".utf8)
        let aiff = Array(head[0..<4]) == Array("FORM".utf8) && (Array(head[8..<12]) == Array("AIFF".utf8) || Array(head[8..<12]) == Array("AIFC".utf8))
        guard wave || aiff else { throw Failure.unsupported }
        func length(_ b: ArraySlice<UInt8>) -> UInt64 {
            let bytes = Array(b)
            let ordered = wave ? Array(bytes.reversed()) : bytes
            return ordered.reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
        }
        let formSize = length(head[4..<8])
        guard formSize >= 4, formSize <= total - 8 else { throw Failure.invalid }
        let end = formSize + 8
        var position: UInt64 = 12
        var count = 0
        var results: [EmbeddedLyricsCandidate] = []
        while position < end {
            guard end - position >= 8 else { throw Failure.invalid }
            count += 1
            guard count <= maximumChunks else { throw Failure.tooLarge }
            let header = Array(try readAt(position, 8))
            let chunkSize = length(header[4..<8])
            let start = position + 8
            guard chunkSize <= end - start else { throw Failure.invalid }
            let padded = chunkSize + (chunkSize & 1)
            guard padded <= end - start else { throw Failure.invalid }
            if Array(header[0..<4]) == Array("id3 ".utf8) || Array(header[0..<4]) == Array("ID3 ".utf8) {
                guard chunkSize >= 10 else { throw Failure.invalid }
                let id3Header = try readAt(start, 10)
                let tagSize = try EmbeddedID3Lyrics.tagLength(id3Header)
                guard UInt64(tagSize) <= chunkSize - 10 else { throw Failure.invalid }
                let tag = try readAt(start + 10, tagSize)
                let found = try EmbeddedID3Lyrics.parse(header: id3Header, tag: tag)
                for item in found where results.count < EmbeddedID3Lyrics.maximumCandidates {
                    results.append(EmbeddedLyricsCandidate(id: results.count, label: "\(wave ? "WAV" : "AIFF") · \(item.label)", result: item.result))
                }
            }
            position = start + padded
        }
        let after = try URL(fileURLWithPath: url.path).resourceValues(forKeys: keys)
        guard after.isRegularFile == true, after.isSymbolicLink != true, after.fileSize == size, after.contentModificationDate == modified else { throw Failure.changed }
        return results
    }
}
