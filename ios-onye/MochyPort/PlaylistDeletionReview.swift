import Foundation

/// Xóa playlist cục bộ theo snapshot đã hiển thị, không đụng tệp hoặc ảnh bìa.
struct PlaylistDeletionReview {
    let targets: [LocalPlaylist]

    static func make(selected: [LocalPlaylist], current: [LocalPlaylist]) -> PlaylistDeletionReview? {
        guard !selected.isEmpty, selected.count <= PlaylistPolicy.maximumPlaylists,
              current.count <= PlaylistPolicy.maximumPlaylists,
              Set(current.map(\.id)).count == current.count,
              Set(selected.map(\.id)).count == selected.count else { return nil }
        let lookup = Dictionary(uniqueKeysWithValues: current.map { ($0.id, $0) })
        guard selected.allSatisfy({ item in
            guard let actual = lookup[item.id] else { return false }
            return PlaylistCoverPolicy.sameTarget(actual, item)
        }) else { return nil }
        return PlaylistDeletionReview(targets: selected)
    }

    func remaining(current: [LocalPlaylist]) -> [LocalPlaylist]? {
        guard Self.make(selected: targets, current: current) != nil else { return nil }
        let removed = Set(targets.map(\.id))
        return current.filter { !removed.contains($0.id) }
    }
}
