import Foundation

enum PlaylistPolicy {
    static let maximumPlaylists = 1_000
    static let maximumTracks = 50_000
    static let maximumAddBatch = 1_000
    static let maximumNameCharacters = 300
    static let maximumTrackIDBytes = 2_000

    static func name(_ input: String) -> String? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(maximumNameCharacters))
    }

    static func copyName(_ original: String) -> String {
        let suffix = " (bản sao)"
        let clean = name(original) ?? "Playlist"
        return String(clean.prefix(maximumNameCharacters - suffix.count)) + suffix
    }

    static func canAdd(trackID: String, isLocal: Bool, count: Int) -> Bool {
        isLocal && !trackID.isEmpty && trackID.utf8.count <= maximumTrackIDBytes && count < maximumTracks
    }
}

struct PlaylistAddPlan {
    let appended: [String]
    let duplicateCount: Int
    let unavailableCount: Int
    let overLimitCount: Int
}

extension PlaylistPolicy {
    /// Giữ thứ tự yêu cầu, không thêm trùng hoặc bài không còn cục bộ.
    static func planAdd(existing: [String], candidates: [String], available: Set<String>, limit: Int = maximumTracks) -> PlaylistAddPlan {
        var seen = Set(existing)
        var added: [String] = []
        var duplicates = 0, unavailable = 0, overLimit = 0
        for (index, id) in candidates.enumerated() {
            guard index < maximumAddBatch else { overLimit += 1; continue }
            guard available.contains(id), canAdd(trackID: id, isLocal: true, count: 0) else { unavailable += 1; continue }
            guard seen.insert(id).inserted else { duplicates += 1; continue }
            guard existing.count + added.count < max(0, limit) else { overLimit += 1; continue }
            added.append(id)
        }
        return PlaylistAddPlan(appended: added, duplicateCount: duplicates,
                               unavailableCount: unavailable, overLimitCount: overLimit)
    }
}

struct PlaylistRemovePlan {
    let result: [String]
    let removed: Int
    let skipped: Int
    let overLimit: Int
}

extension PlaylistPolicy {
    static let maximumRemovalBatch = 1_000
    static func planRemove(existing: [String], candidates: [String]) -> PlaylistRemovePlan {
        let available = Set(existing)
        var chosen = Set<String>()
        var skipped = 0, overLimit = 0
        for (index, id) in candidates.enumerated() {
            guard index < maximumRemovalBatch else { overLimit += 1; continue }
            guard available.contains(id), chosen.insert(id).inserted else { skipped += 1; continue }
        }
        let result = existing.filter { !chosen.contains($0) }
        return PlaylistRemovePlan(result: result, removed: existing.count - result.count,
                                  skipped: skipped, overLimit: overLimit)
    }
}

/// Chỉ lưu trong RAM; không hoàn tác nếu thứ tự/nội dung đã đổi sau lần gỡ.
struct PlaylistRemovalUndo {
    let playlistID: UUID
    let before: [String]
    let expected: [String]
    var invalidated = false

    func restoredIDs(current: [String]) -> [String]? {
        guard !invalidated, current == expected, before.count <= PlaylistPolicy.maximumTracks else { return nil }
        return before
    }
}

enum PlaylistRemovalUndoResult {
    case restored, unavailable, conflict, encodingFailed
}

extension PlaylistPolicy {
    /// needle đã chuẩn hóa một lần cho mỗi lần lọc danh sách.
    static func matchesSearch(needle: String, title: String, artist: String, album: String, filename: String) -> Bool {
        LibrarySearch.matches(needle: needle, fields: [title, artist, album, filename])
    }
}

extension PlaylistPolicy {
    /// Chỉ sắp xếp những ID có key; ID thiếu tệp vẫn ở đúng vị trí ban đầu.
    static func sortedIDs(_ ids: [String], keys: [String: LibrarySortKey], order: LibrarySort) -> [String]? {
        guard ids.count <= maximumTracks, Set(ids).count == ids.count,
              ids.allSatisfy({ id in keys[id].map { $0.id == id } ?? true }) else { return nil }
        let sorted = ids.compactMap { keys[$0] }.sorted { LibrarySortRules.less($0, $1, by: order) }.map(\.id)
        var iterator = sorted.makeIterator()
        return ids.map { keys[$0] == nil ? $0 : (iterator.next() ?? $0) }
    }
}

/// Snapshot cho bước xác nhận gỡ; chỉ chứa tham chiếu và không thay đổi tệp.
struct PlaylistReviewedRemoval {
    let playlistID: UUID
    let before: [String]
    let selected: Set<String>
    let result: [String]

    static func make(playlistID: UUID, before: [String], selected: Set<String>) -> PlaylistReviewedRemoval? {
        guard before.count <= PlaylistPolicy.maximumTracks, Set(before).count == before.count,
              before.allSatisfy({ !$0.isEmpty && $0.utf8.count <= PlaylistPolicy.maximumTrackIDBytes }),
              !selected.isEmpty, selected.count <= PlaylistPolicy.maximumRemovalBatch,
              selected.isSubset(of: Set(before)) else { return nil }
        let ordered = before.filter { selected.contains($0) }
        let plan = PlaylistPolicy.planRemove(existing: before, candidates: ordered)
        guard plan.removed == selected.count, plan.skipped == 0, plan.overLimit == 0 else { return nil }
        return PlaylistReviewedRemoval(playlistID: playlistID, before: before, selected: selected, result: plan.result)
    }

    func isValid(playlistID: UUID, current: [String]) -> Bool {
        guard self.playlistID == playlistID, current == before,
              let fresh = Self.make(playlistID: playlistID, before: current, selected: selected) else { return false }
        return fresh.result == result
    }
}
