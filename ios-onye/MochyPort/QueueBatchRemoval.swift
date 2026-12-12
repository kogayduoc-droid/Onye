import Foundation

struct QueueBatchRemovalPlan {
    let original: [String]
    let current: String
    let removal: Set<String>
    let skipped: Int
}

enum QueueBatchRemoval {
    static let maximumSelection = 1_000
    static func plan(queue: [String], current: String, selected: Set<String>) -> QueueBatchRemovalPlan? {
        guard !current.isEmpty, queue.count <= QueueRules.maximumQueue, queue.allSatisfy({ !$0.isEmpty }),
              queue.contains(current), Set(queue).count == queue.count,
              !selected.isEmpty, selected.count <= maximumSelection else { return nil }
        let available = Set(queue)
        let removal = selected.intersection(available).subtracting([current])
        return QueueBatchRemovalPlan(original: queue, current: current, removal: removal, skipped: selected.count - removal.count)
    }
    static func canApply(_ plan: QueueBatchRemovalPlan, queue: [String], current: String?) -> Bool {
        guard current == plan.current, queue == plan.original, !plan.removal.isEmpty,
              let verified = self.plan(queue: queue, current: plan.current, selected: plan.removal) else { return false }
        return verified.removal == plan.removal
    }
}

/// Chỉ giữ trong RAM của màn hình; bài máy chủ có thể chứa URL xác thực trong bộ nhớ.
struct QueueBatchRemovalUndo {
    let original: [String]
    let after: [String]
    let current: String
    let removedTracks: [Track]
}

extension QueueBatchRemoval {
    static func canUndo(original: [String], after: [String], removed: [String], current: String,
                        actual: [String], actualCurrent: String?, shuffle: Bool) -> Bool {
        guard !shuffle, current == actualCurrent, actual == after, original.count <= QueueRules.maximumQueue,
              original.allSatisfy({ !$0.isEmpty }), after.allSatisfy({ !$0.isEmpty }), removed.allSatisfy({ !$0.isEmpty }),
              Set(original).count == original.count, Set(after).count == after.count,
              Set(removed).count == removed.count, original.contains(current), after.contains(current),
              !removed.contains(current) else { return false }
        let removedSet = Set(removed)
        guard !removedSet.isEmpty, removedSet.count <= maximumSelection else { return false }
        return original.filter { !removedSet.contains($0) } == after &&
            removedSet.isSubset(of: Set(original)) && removedSet.isDisjoint(with: Set(after))
    }
}
