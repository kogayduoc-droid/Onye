import Foundation

struct PlaylistDuplicateItem: Equatable {
    let id: String
    let title: String
    let artist: String?
}

struct PlaylistDuplicateKey: Hashable {
    let title: String
    let artist: String
}

struct PlaylistDuplicateGroup: Identifiable, Equatable {
    let id: PlaylistDuplicateKey
    let items: [PlaylistDuplicateItem]
}

struct PlaylistDuplicateScan: Equatable {
    let playlistID: UUID
    let playlistIDs: [String]
    let items: [PlaylistDuplicateItem]
    let groups: [PlaylistDuplicateGroup]
    let missingCount: Int
    let skippedMetadata: Int
}

struct PlaylistDuplicateRemoval {
    let scan: PlaylistDuplicateScan
    let selected: Set<String>
}

enum PlaylistPossibleDuplicates {
    static let maximumTracks = 10_000
    private static func normalized(_ value: String) -> String {
        LibrarySearch.normalized(value).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    static func scan(playlistID: UUID, ids: [String], items: [PlaylistDuplicateItem]) -> PlaylistDuplicateScan? {
        guard ids.count <= maximumTracks, Set(ids).count == ids.count,
              ids.allSatisfy({ !$0.isEmpty && $0.utf8.count <= PlaylistPolicy.maximumTrackIDBytes }),
              items.count <= ids.count, Set(items.map(\.id)).count == items.count else { return nil }
        let positions = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($0.element, $0.offset) })
        guard items.allSatisfy({ positions[$0.id] != nil && $0.title.utf8.count <= 8_000 && ($0.artist?.utf8.count ?? 0) <= 8_000 }) else { return nil }
        let ordered = items.sorted { (positions[$0.id] ?? 0) < (positions[$1.id] ?? 0) }
        var grouped: [PlaylistDuplicateKey: [PlaylistDuplicateItem]] = [:]
        var keyOrder: [PlaylistDuplicateKey] = []
        var skipped = 0
        for item in ordered {
            let title = normalized(item.title), artist = normalized(item.artist ?? "")
            guard !title.isEmpty, !artist.isEmpty,
                  title.rangeOfCharacter(from: .alphanumerics) != nil,
                  artist.rangeOfCharacter(from: .alphanumerics) != nil else { skipped += 1; continue }
            let key = PlaylistDuplicateKey(title: title, artist: artist)
            if grouped[key] == nil { grouped[key] = []; keyOrder.append(key) }
            grouped[key, default: []].append(item)
        }
        let groups = keyOrder.compactMap { key -> PlaylistDuplicateGroup? in
            guard let values = grouped[key], values.count > 1 else { return nil }
            return PlaylistDuplicateGroup(id: key, items: values)
        }
        return PlaylistDuplicateScan(playlistID: playlistID, playlistIDs: ids, items: ordered, groups: groups,
                                     missingCount: ids.count - items.count, skippedMetadata: skipped)
    }

    static func removal(scan: PlaylistDuplicateScan, selected: Set<String>) -> PlaylistDuplicateRemoval? {
        guard !selected.isEmpty, selected.count <= PlaylistPolicy.maximumRemovalBatch else { return nil }
        let groupedIDs = Set(scan.groups.flatMap { $0.items.map(\.id) })
        guard selected.isSubset(of: groupedIDs),
              scan.groups.allSatisfy({ group in group.items.contains { !selected.contains($0.id) } }) else { return nil }
        return PlaylistDuplicateRemoval(scan: scan, selected: selected)
    }

    static func stillValid(_ plan: PlaylistDuplicateRemoval, current: PlaylistDuplicateScan?) -> Bool {
        guard let current = current, current == plan.scan, let fresh = removal(scan: current, selected: plan.selected) else { return false }
        return fresh.selected == plan.selected
    }
}
