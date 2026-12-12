import Foundation

struct PlaylistMissingRemovalPlan {
    let result: [String]
    let removed: Int
    let skipped: Int
}

enum PlaylistMissingRemoval {
    // Chỉ nhận danh sách chọn tường minh, kiểm tra lại trạng thái ngay khi lưu.
    static func plan(ids: [String], available: Set<String>, selected: Set<String>) -> PlaylistMissingRemovalPlan? {
        guard ids.count <= PlaylistPolicy.maximumTracks, Set(ids).count == ids.count,
              selected.count <= PlaylistPolicy.maximumRemovalBatch else { return nil }
        let present = Set(ids)
        let chosen = selected.intersection(present).subtracting(available)
        return PlaylistMissingRemovalPlan(result: ids.filter { !chosen.contains($0) },
                                          removed: chosen.count, skipped: selected.count - chosen.count)
    }
}
