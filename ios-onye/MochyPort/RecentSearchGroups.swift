import Foundation

enum RecentSearchGroup: Hashable {
    case artist(LocalArtistKey)
    case album(AlbumGroupKey)
    case playlist(UUID)

    var title: String {
        switch self {
        case .artist(let key): return key.displayName
        case .album(let key): return key.displayName
        case .playlist: return "Playlist"
        }
    }
    var subtitle: String {
        switch self {
        case .artist: return "Nghệ sĩ cục bộ"
        case .album(let key): return "Album cục bộ · " + key.displayArtist
        case .playlist: return "Playlist cục bộ"
        }
    }
    var valid: Bool {
        func acceptable(_ text: String?) -> Bool {
            guard let text = text else { return true }
            return !text.isEmpty && text.utf8.count <= PlaylistPolicy.maximumTrackIDBytes
        }
        switch self {
        case .artist(.unknown): return true
        case .artist(.known(let name)): return acceptable(name)
        case .album(let key): return acceptable(key.name) && acceptable(key.artist)
        case .playlist: return true
        }
    }
}

enum RecentSearchGroups {
    static let maximum = 30

    static func valid(_ groups: [RecentSearchGroup]) -> Bool {
        groups.count <= maximum && Set(groups).count == groups.count && groups.allSatisfy(\.valid)
    }

    static func record(_ group: RecentSearchGroup, query: String, available: Set<RecentSearchGroup>, existing: [RecentSearchGroup]) -> [RecentSearchGroup]? {
        guard !LibrarySearch.normalized(query).isEmpty, group.valid, available.contains(group), valid(existing) else { return nil }
        return Array(([group] + existing.filter { $0 != group }).prefix(maximum))
    }

    static func clearing(expected: [RecentSearchGroup], current: [RecentSearchGroup]) -> [RecentSearchGroup]? {
        guard valid(expected), valid(current), expected == current else { return nil }
        return []
    }
}
