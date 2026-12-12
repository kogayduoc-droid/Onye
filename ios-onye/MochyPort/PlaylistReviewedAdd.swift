import Foundation

/// Bản xem trước cho thêm nhiều bài cục bộ vào một playlist.
struct PlaylistReviewedAdd {
    let playlistID: UUID
    let before: [String]
    let selected: Set<String>
    let orderedSelected: [String]
    let appended: [String]
    let duplicates: Int
    let overLimit: Int

    static func make(playlist: LocalPlaylist, libraryIDs: [String], selected: Set<String>) -> PlaylistReviewedAdd? {
        guard playlist.trackIDs.count <= PlaylistPolicy.maximumTracks,
              Set(playlist.trackIDs).count == playlist.trackIDs.count,
              playlist.trackIDs.allSatisfy({ !$0.isEmpty && $0.utf8.count <= PlaylistPolicy.maximumTrackIDBytes }),
              !selected.isEmpty, selected.count <= PlaylistPolicy.maximumAddBatch else { return nil }
        let ordered = LibraryRules.unique(libraryIDs.filter { selected.contains($0) }, key: { $0 })
        guard ordered.count == selected.count, Set(ordered) == selected else { return nil }
        let plan = PlaylistPolicy.planAdd(existing: playlist.trackIDs, candidates: ordered, available: Set(ordered))
        guard plan.unavailableCount == 0 else { return nil }
        return PlaylistReviewedAdd(playlistID: playlist.id, before: playlist.trackIDs, selected: selected,
                                   orderedSelected: ordered, appended: plan.appended,
                                   duplicates: plan.duplicateCount, overLimit: plan.overLimitCount)
    }

    func isValid(playlist: LocalPlaylist, libraryIDs: [String]) -> Bool {
        guard playlist.id == playlistID, playlist.trackIDs == before,
              let current = Self.make(playlist: playlist, libraryIDs: libraryIDs, selected: selected) else { return false }
        return current.orderedSelected == orderedSelected && current.appended == appended &&
            current.duplicates == duplicates && current.overLimit == overLimit
    }
}
