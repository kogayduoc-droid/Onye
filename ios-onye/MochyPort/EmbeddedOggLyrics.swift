import Foundation

enum EmbeddedOggLyrics {
    static let maximumPrefixBytes = 4_000_000
    static let maximumPages = 128
    static let maximumPacket = 2_000_008
    enum Failure: Error { case unsupported, invalid, tooLarge, changed }

    static func parse(_ data: Data) throws -> [EmbeddedLyricsCandidate] {
        guard data.count <= maximumPrefixBytes else { throw Failure.tooLarge }
        let bytes = Array(data)
        var pos = 0, pageCount = 0, packetIndex = 0
        var serial: [UInt8]?
        var previousSequence: UInt32?
        var partial = false
        var packet = Data()
        var codec: String?
        while pageCount < maximumPages {
            guard pos <= bytes.count, bytes.count - pos >= 27 else { throw Failure.invalid }
            guard bytes[pos..<(pos + 4)].elementsEqual([79, 103, 103, 83]), bytes[pos + 4] == 0 else { throw Failure.unsupported }
            let flags = bytes[pos + 5]
            guard flags & ~UInt8(7) == 0 else { throw Failure.invalid }
            let thisSerial = Array(bytes[(pos + 14)..<(pos + 18)])
            let seq = UInt32(bytes[pos + 18]) | (UInt32(bytes[pos + 19]) << 8) | (UInt32(bytes[pos + 20]) << 16) | (UInt32(bytes[pos + 21]) << 24)
            if pageCount == 0 {
                guard flags & 2 != 0, flags & 1 == 0 else { throw Failure.invalid }
                serial = thisSerial
            } else {
                guard serial == thisSerial, flags & 2 == 0, (flags & 1 != 0) == partial,
                      let previous = previousSequence, seq == previous &+ 1 else { throw Failure.unsupported }
            }
            previousSequence = seq
            let segments = Int(bytes[pos + 26])
            guard bytes.count - pos >= 27 + segments else { throw Failure.invalid }
            let sizes = Array(bytes[(pos + 27)..<(pos + 27 + segments)])
            let total = sizes.reduce(0) { $0 + Int($1) }
            guard total <= bytes.count - pos - 27 - segments else { throw Failure.invalid }
            var body = pos + 27 + segments
            for lengthByte in sizes {
                let length = Int(lengthByte)
                guard length <= maximumPacket - packet.count else { throw Failure.tooLarge }
                packet.append(contentsOf: bytes[body..<(body + length)])
                body += length
                partial = lengthByte == 255
                if !partial {
                    if packetIndex == 0 {
                        if packet.count >= 19 && packet.starts(with: Data("OpusHead".utf8)) { codec = "Opus" }
                        else if packet.count >= 30 && packet.starts(with: Data([1, 118, 111, 114, 98, 105, 115])) { codec = "Ogg Vorbis" }
                        else { throw Failure.unsupported }
                    } else if packetIndex == 1 {
                        let prefix: Int
                        let suffix: EmbeddedFLACLyrics.CommentSuffix
                        if codec == "Opus", packet.starts(with: Data("OpusTags".utf8)) { prefix = 8; suffix = .opusPadding }
                        else if codec == "Ogg Vorbis", packet.starts(with: Data([3, 118, 111, 114, 98, 105, 115])) { prefix = 7; suffix = .vorbisFraming }
                        else { throw Failure.unsupported }
                        let comments = try EmbeddedFLACLyrics.parseComments(Data(packet.dropFirst(prefix)), suffix: suffix, source: codec ?? "Ogg")
                        return comments
                    }
                    packetIndex += 1; packet.removeAll(keepingCapacity: true)
                }
            }
            pos = body; pageCount += 1
            if flags & 4 != 0 { throw Failure.invalid }
        }
        throw Failure.tooLarge
    }

    static func read(_ url: URL) throws -> [EmbeddedLyricsCandidate] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        let before = try URL(fileURLWithPath: url.path).resourceValues(forKeys: keys)
        guard url.isFileURL, before.isRegularFile == true, before.isSymbolicLink != true,
              let size = before.fileSize, size >= 0, let modified = before.contentModificationDate else { throw Failure.invalid }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var prefix = Data()
        while prefix.count < maximumPrefixBytes {
            guard let chunk = try file.read(upToCount: min(65_536, maximumPrefixBytes - prefix.count)), !chunk.isEmpty else { break }
            prefix.append(chunk)
        }
        let after = try URL(fileURLWithPath: url.path).resourceValues(forKeys: keys)
        guard after.isRegularFile == true, after.isSymbolicLink != true, after.fileSize == size, after.contentModificationDate == modified else { throw Failure.changed }
        return try parse(prefix)
    }
}
