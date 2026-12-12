import Foundation

struct QueueBatchMovePlan {
    let original: [String]
    let result: [String]
    let current: String
    let chosen: [String]
    let skipped: Int
    let next: Bool
    let shuffle: Bool
}

enum QueueBatchMove {
    static func plan(queue: [String], current: String, selected: Set<String>, next: Bool, shuffle: Bool) -> QueueBatchMovePlan? {
        guard !selected.isEmpty, selected.count <= QueueBatchRemoval.maximumSelection,
              Set(queue).count == queue.count, queue.count <= QueueRules.maximumQueue, queue.contains(current) else { return nil }
        let chosen = queue.filter { selected.contains($0) && $0 != current }
        guard let placement = QueueRules.placingMany(chosen, in: queue, current: current, next: next), placement.accepted == chosen else { return nil }
        return QueueBatchMovePlan(original: queue, result: placement.result, current: current, chosen: chosen,
                                  skipped: selected.count - chosen.count, next: next, shuffle: shuffle)
    }

    static func canApply(_ plan: QueueBatchMovePlan, queue: [String], current: String?, shuffle: Bool) -> Bool {
        guard current == plan.current, queue == plan.original, shuffle == plan.shuffle, !plan.chosen.isEmpty,
              let verified = self.plan(queue: queue, current: plan.current, selected: Set(plan.chosen), next: plan.next, shuffle: shuffle) else { return false }
        return verified.result == plan.result && verified.chosen == plan.chosen
    }

    static func canUndo(_ plan: QueueBatchMovePlan, queue: [String], current: String?, shuffle: Bool) -> Bool {
        guard !shuffle, current == plan.current, queue == plan.result,
              let verified = self.plan(queue: plan.original, current: plan.current, selected: Set(plan.chosen), next: plan.next, shuffle: plan.shuffle) else { return false }
        return !plan.chosen.isEmpty && verified.chosen == plan.chosen && verified.result == plan.result
    }
}
