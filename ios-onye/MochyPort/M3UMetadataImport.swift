import Foundation

struct M3UExtendedEntry: Equatable {
    let artist: String
    let title: String
}
struct M3UExtendedInput {
    let entries: [M3UExtendedEntry]
    let invalidCount: Int
}
struct M3UMetadataTrack {
    let id: String
    let title: String
    let artist: String
}
struct M3UMetadataPlan: Equatable {
    let ids: [String]
    let missing: Int
    let ambiguous: Int
    let duplicates: Int
    let invalid: Int
}

enum M3UImportMode: String, CaseIterable, Identifiable {
    case filename = "Tên tệp đơn"
    case path = "Tên từ đường dẫn"
    case metadata = "Tên bài + nghệ sĩ (EXTINF)"
    var id: String { rawValue }
}

enum M3UMetadataImport {
    static let maximum = 10_000
    static let maximumTracks = 50_000
    private struct Key: Hashable { let title: String; let artist: String }
    private static func key(title: String, artist: String) -> Key? {
        func normalized(_ text: String) -> String? {
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping.lowercased()
            guard !value.isEmpty, value.utf8.count <= 2_000,
                  !value.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { return nil }
            return value
        }
        guard let title = normalized(title), let artist = normalized(artist) else { return nil }
        return Key(title: title, artist: artist)
    }

    /// Đọc riêng metadata EXTINF "nghệ sĩ - bài", không sử dụng đường dẫn hay URL sau đó.
    static func parse(_ data: Data) -> M3UExtendedInput? {
        guard data.count <= 2_000_000, let input = String(data: data, encoding: .utf8) else { return nil }
        var result: [M3UExtendedEntry] = []
        var total = 0, invalid = 0
        for line in input.components(separatedBy: .newlines) {
            let clean = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard clean.uppercased().hasPrefix("#EXTINF:") else { continue }
            total += 1
            guard total <= maximum else { return nil }
            guard clean.utf8.count <= 8_000, let comma = clean.firstIndex(of: ",") else { invalid += 1; continue }
            let label = String(clean[clean.index(after: comma)...])
            guard let separator = label.range(of: " - ") else { invalid += 1; continue }
            let artist = String(label[..<separator.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let title = String(label[separator.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard key(title: title, artist: artist) != nil else { invalid += 1; continue }
            result.append(M3UExtendedEntry(artist: artist, title: title))
        }
        return M3UExtendedInput(entries: result, invalidCount: invalid)
    }

    /// Chỉ chọn khi đúng một bài trong thư viện khớp tên và nghệ sĩ; không đoán bản thu.
    static func resolve(_ input: M3UExtendedInput, tracks: [M3UMetadataTrack], ambiguousIDs: Set<String> = []) -> M3UMetadataPlan? {
        guard input.entries.count <= maximum, tracks.count <= maximumTracks else { return nil }
        var groups: [Key: [String]] = [:]
        for track in tracks {
            guard M3UCodec.validFilename(track.id), let k = key(title: track.title, artist: track.artist) else { continue }
            groups[k, default: []].append(track.id)
        }
        var ids: [String] = [], seen = Set<String>()
        var missing = 0, ambiguous = 0, duplicates = 0
        for entry in input.entries {
            guard let k = key(title: entry.title, artist: entry.artist), let matches = groups[k], !matches.isEmpty else { missing += 1; continue }
            guard matches.count == 1, let id = matches.first, !ambiguousIDs.contains(id) else { ambiguous += 1; continue }
            guard seen.insert(id).inserted else { duplicates += 1; continue }
            ids.append(id)
        }
        return M3UMetadataPlan(ids: ids, missing: missing, ambiguous: ambiguous, duplicates: duplicates, invalid: input.invalidCount)
    }
}
