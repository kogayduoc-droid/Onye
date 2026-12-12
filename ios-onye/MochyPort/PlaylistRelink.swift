import Foundation

struct PlaylistRelinkPlan {
    let playlistID: UUID
    let missingID: String
    let replacementID: String
    let before: [String]
    let after: [String]
    var replacementSnapshot: AudioDeletionSnapshot? = nil
}

enum PlaylistRelinkPolicy {
    static func plan(playlistID: UUID, ids: [String], available: Set<String>, missing: String, replacement: String) -> PlaylistRelinkPlan? {
        guard ids.count <= PlaylistPolicy.maximumTracks, Set(ids).count == ids.count,
              !missing.isEmpty, !replacement.isEmpty, replacement.utf8.count <= PlaylistPolicy.maximumTrackIDBytes,
              !available.contains(missing), available.contains(replacement), !ids.contains(replacement),
              let index = ids.firstIndex(of: missing) else { return nil }
        var changed = ids
        changed[index] = replacement
        return PlaylistRelinkPlan(playlistID: playlistID, missingID: missing, replacementID: replacement, before: ids, after: changed)
    }
    static func stillValid(_ plan: PlaylistRelinkPlan, ids: [String], available: Set<String>) -> Bool {
        guard ids == plan.before,
              let current = self.plan(playlistID: plan.playlistID, ids: ids, available: available,
                                      missing: plan.missingID, replacement: plan.replacementID) else { return false }
        return current.after == plan.after
    }
}
