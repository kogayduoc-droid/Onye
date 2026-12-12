import Foundation

struct AlbumSortKey {
    let disc: Int?
    let track: Int?
    let title: String
}

enum AlbumRules {
    static func less(_ lhs: AlbumSortKey, _ rhs: AlbumSortKey) -> Bool {
        let leftDisc = lhs.disc.flatMap { $0 > 0 ? $0 : nil } ?? 1
        let rightDisc = rhs.disc.flatMap { $0 > 0 ? $0 : nil } ?? 1
        if leftDisc != rightDisc { return leftDisc < rightDisc }
        let leftTrack = lhs.track.flatMap { $0 > 0 ? $0 : nil } ?? Int.max
        let rightTrack = rhs.track.flatMap { $0 > 0 ? $0 : nil } ?? Int.max
        if leftTrack != rightTrack { return leftTrack < rightTrack }
        return lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
    }

    /// Các tag dạng "3" hoặc "3/12"; không nhận số 0 hoặc số quá lớn.
    static func number(from text: String) -> Int? {
        let first = text.split(separator: "/", maxSplits: 1).first.map(String.init) ?? ""
        guard let result = Int(first.trimmingCharacters(in: .whitespacesAndNewlines)), (1...9999).contains(result) else { return nil }
        return result
    }
}

/// Nil khác với tên thật trùng chuỗi hiển thị "không rõ".
struct AlbumGroupKey: Hashable {
    let name: String?
    let artist: String?
    var displayName: String { name ?? "Album không rõ" }
    var displayArtist: String { artist ?? "Nghệ sĩ không rõ" }
}

enum AlbumGrouping {
    private static func clean(_ value: String?) -> String? {
        guard let text = value?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }
    static func key(album: String?, albumArtist: String?, artist: String?) -> AlbumGroupKey {
        AlbumGroupKey(name: clean(album), artist: clean(albumArtist) ?? clean(artist))
    }
    private static func compare(_ lhs: String?, _ rhs: String?) -> ComparisonResult {
        switch (lhs, rhs) {
        case (nil, nil): return .orderedSame
        case (nil, _): return .orderedDescending
        case (_, nil): return .orderedAscending
        case let (left?, right?):
            let result = left.localizedStandardCompare(right)
            if result != .orderedSame { return result }
            return left == right ? .orderedSame : (left < right ? .orderedAscending : .orderedDescending)
        }
    }
    static func less(_ lhs: AlbumGroupKey, _ rhs: AlbumGroupKey) -> Bool {
        let name = compare(lhs.name, rhs.name)
        return name == .orderedSame ? compare(lhs.artist, rhs.artist) == .orderedAscending : name == .orderedAscending
    }
}
