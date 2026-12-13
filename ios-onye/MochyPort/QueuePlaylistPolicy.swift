import Foundation

struct QueuePlaylistItem {
    let id: String
    let isLocal: Bool
    var snapshotURL: URL? = nil
}

struct QueuePlaylistPlan: Equatable {
    let ids: [String]
    let remote: Int
    let unavailable: Int
    let duplicates: Int
    let overLimit: Int
}

enum QueuePlaylistPolicy {
    static func make(items: [QueuePlaylistItem], available: Set<String>, limit: Int = PlaylistPolicy.maximumTracks,
                     matchesSnapshot: ((QueuePlaylistItem) -> Bool)? = nil) -> QueuePlaylistPlan {
        var ids: [String] = []
        var seen = Set<String>()
        var remote = 0, unavailable = 0, duplicates = 0, overLimit = 0
        for item in items {
            guard item.isLocal else { remote += 1; continue }
            guard available.contains(item.id), matchesSnapshot?(item) ?? true, PlaylistPolicy.canAdd(trackID: item.id, isLocal: true, count: 0) else { unavailable += 1; continue }
            guard seen.insert(item.id).inserted else { duplicates += 1; continue }
            guard ids.count < max(0, limit) else { overLimit += 1; continue }
            ids.append(item.id)
        }
        return QueuePlaylistPlan(ids: ids, remote: remote, unavailable: unavailable,
                                 duplicates: duplicates, overLimit: overLimit)
    }
}
