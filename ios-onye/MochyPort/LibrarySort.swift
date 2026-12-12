import Foundation

enum LibrarySort: String, CaseIterable, Identifiable {
    case filename, title, artist, album, createdDate, mostPlayed, leastPlayed, lastListened
    var id: String { rawValue }
    var label: String {
        switch self {
        case .filename: return "Tên tệp"
        case .title: return "Tên bài"
        case .artist: return "Nghệ sĩ"
        case .album: return "Album"
        case .createdDate: return "Ngày tạo tệp (mới trước)"
        case .mostPlayed: return "Lượt nghe (nhiều trước)"
        case .leastPlayed: return "Lượt nghe (ít trước)"
        case .lastListened: return "Lượt nghe gần nhất"
        }
    }
}

struct LibrarySortKey {
    let id: String
    let filename: String
    let title: String
    let artist: String?
    let album: String?
    var createdAt: Date? = nil
    var playCount: Int = 0
    var lastListenedAt: Double? = nil
}

enum LibrarySortRules {
    private static func nonEmpty(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }

    static func less(_ a: LibrarySortKey, _ b: LibrarySortKey, by order: LibrarySort) -> Bool {
        if order == .mostPlayed || order == .leastPlayed {
            let left = max(0, a.playCount), right = max(0, b.playCount)
            if left != right { return order == .mostPlayed ? left > right : left < right }
        }
        if order == .lastListened {
            let left = a.lastListenedAt.flatMap { $0.isFinite && (0...LocalLastListens.maximumTimestamp).contains($0) ? $0 : nil }
            let right = b.lastListenedAt.flatMap { $0.isFinite && (0...LocalLastListens.maximumTimestamp).contains($0) ? $0 : nil }
            if left == nil && right != nil { return false }
            if left != nil && right == nil { return true }
            if let x = left, let y = right, x != y { return x > y }
        }
        if order == .createdDate {
            let left = a.createdAt?.timeIntervalSinceReferenceDate
            let right = b.createdAt?.timeIntervalSinceReferenceDate
            let validLeft = left.flatMap { $0.isFinite ? $0 : nil }
            let validRight = right.flatMap { $0.isFinite ? $0 : nil }
            if validLeft == nil && validRight != nil { return false }
            if validLeft != nil && validRight == nil { return true }
            if let x = validLeft, let y = validRight, x != y { return x > y }
        }
        let primaryA: String?
        let primaryB: String?
        switch order {
        case .filename: primaryA = a.filename; primaryB = b.filename
        case .title: primaryA = a.title; primaryB = b.title
        case .artist: primaryA = nonEmpty(a.artist); primaryB = nonEmpty(b.artist)
        case .album: primaryA = nonEmpty(a.album); primaryB = nonEmpty(b.album)
        case .createdDate, .mostPlayed, .leastPlayed, .lastListened: primaryA = nil; primaryB = nil
        }
        if primaryA == nil && primaryB != nil { return false }
        if primaryA != nil && primaryB == nil { return true }
        if let left = primaryA, let right = primaryB {
            let result = left.localizedStandardCompare(right)
            if result != .orderedSame { return result == .orderedAscending }
        }
        let titles = a.title.localizedStandardCompare(b.title)
        if titles != .orderedSame { return titles == .orderedAscending }
        return a.id < b.id
    }
}
