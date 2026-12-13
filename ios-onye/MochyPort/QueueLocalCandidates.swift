import Foundation

struct QueueLocalCandidate {
    let id: String
    let isLocal: Bool
    let matchesSnapshot: Bool
}

struct QueueLocalCandidatePlan {
    let ids: [String]
    let skipped: Int
    let beyondBatch: Int
}

enum QueueLocalCandidates {
    /// Giới hạn trên danh sách gốc, không để các mục bị lọc kéo bài ở ngoài lô vào.
    static func plan(_ input: [QueueLocalCandidate], localLibraryIDs: [String], remoteQueueIDs: Set<String>) -> QueueLocalCandidatePlan {
        var unique = Set<String>(), ambiguous = Set<String>()
        for id in localLibraryIDs where !unique.insert(id).inserted { ambiguous.insert(id) }
        var ids: [String] = []
        var skipped = 0
        for candidate in input.prefix(QueueRules.maximumBatch) {
            guard candidate.isLocal, candidate.matchesSnapshot, !candidate.id.isEmpty, unique.contains(candidate.id),
                  !ambiguous.contains(candidate.id), !remoteQueueIDs.contains(candidate.id) else { skipped += 1; continue }
            ids.append(candidate.id)
        }
        return QueueLocalCandidatePlan(ids: ids, skipped: skipped, beyondBatch: max(0, input.count - QueueRules.maximumBatch))
    }
}
