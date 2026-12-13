import Foundation

/// Chỉ thay đổi thứ tự hiển thị/phát, không sửa playlist đã lưu.
enum PlaylistViewSort: String, CaseIterable, Identifiable {
    case custom, title, artist, album, created, plays, recent, listeningTime
    static let preferenceKey = "onye.playlist.viewSort"
    static let reversePreferenceKey = "onye.playlist.viewSortReversed"
    static func selection(_ raw: String) -> PlaylistViewSort { PlaylistViewSort(rawValue: raw) ?? .custom }
    var id: String { rawValue }
    var label: String {
        switch self {
        case .custom: return "Thứ tự đã lưu"
        case .title: return "Tên bài"
        case .artist: return "Nghệ sĩ"
        case .album: return "Album"
        case .created: return "Ngày tạo tệp"
        case .plays: return "Lượt nghe cục bộ"
        case .recent: return "Nghe gần nhất"
        case .listeningTime: return "Thời gian nghe ước tính"
        }
    }
    var librarySort: LibrarySort? {
        switch self {
        case .custom, .listeningTime: return nil
        case .title: return .title
        case .artist: return .artist
        case .album: return .album
        case .created: return .createdDate
        case .plays: return .mostPlayed
        case .recent: return .lastListened
        }
    }
}

enum PlaylistViewSortRules {
    static func sorted(_ keys: [LibrarySortKey], order: PlaylistViewSort, reversed: Bool,
                       listeningTimes: [String: Double] = [:]) -> [String] {
        if order == .listeningTime {
            func valid(_ value: Double?) -> Double? {
                guard let value = value, value.isFinite, value >= 0 else { return nil }
                return value
            }
            func less(_ a: LibrarySortKey, _ b: LibrarySortKey) -> Bool {
                let left = valid(listeningTimes[a.id]), right = valid(listeningTimes[b.id])
                if left == nil && right != nil { return false }
                if left != nil && right == nil { return true }
                if let left = left, let right = right, left != right { return left > right }
                return LibrarySortRules.less(a, b, by: .title)
            }
            return keys.sorted { reversed ? less($1, $0) : less($0, $1) }.map(\.id)
        }
        guard let sort = order.librarySort else { return keys.map(\.id) }
        return keys.sorted { a, b in
            reversed ? LibrarySortRules.less(b, a, by: sort) : LibrarySortRules.less(a, b, by: sort)
        }.map(\.id)
    }
    static func canDrag(locked: Bool, searching: Bool, order: PlaylistViewSort) -> Bool {
        order == .custom && PlaylistOrderLock.canDrag(locked: locked, searching: searching)
    }
}
