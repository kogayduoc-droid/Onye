import Foundation

enum QueueRules {
    static func canMove(count: Int, source: IndexSet, destination: Int) -> Bool {
        count >= 0 && !source.isEmpty && destination >= 0 && destination <= count && source.allSatisfy { $0 >= 0 && $0 < count }
    }

    /// Map các ID đã thấy sang chỉ số hiện tại; bảo vệ bài đang phát và tránh chỉ số cũ.
    static func removalOffsets(ids: Set<String>, current: String?, queue: [String]) -> IndexSet {
        IndexSet(queue.enumerated().compactMap { index, id in
            ids.contains(id) && id != current ? index : nil
        })
    }

    /// Chuyển bài đã có hoặc thêm bài mới; không nhân bản ID, không di chuyển bài hiện tại.
    static func placing(_ target: String, in ids: [String], current: String, next: Bool,
                        limit: Int = maximumQueue) -> [String]? {
        guard limit > 0, ids.count <= maximumQueue, Set(ids).count == ids.count,
              ids.allSatisfy({ !$0.isEmpty }), target != current, ids.contains(current), !target.isEmpty,
              ids.contains(target) || ids.count < limit else { return nil }
        var result = ids.filter { $0 != target }
        if next, let currentIndex = result.firstIndex(of: current) {
            result.insert(target, at: currentIndex + 1)
        } else {
            result.append(target)
        }
        return result
    }
}

struct QueueBatchPlan {
    let result: [String]
    let accepted: [String]
    let skipped: Int
    let overLimit: Int

    func includingFilteredOut(_ count: Int) -> QueueBatchPlan {
        QueueBatchPlan(result: result, accepted: accepted,
                       skipped: skipped + max(0, count), overLimit: overLimit)
    }
}

extension QueueRules {
    static let maximumBatch = 1_000
    static let maximumQueue = 50_000

    /// Đưa bài hợp lệ lên sau bài hiện tại hoặc xuống cuối, giữ thứ tự lựa chọn.
    static func placingMany(_ candidates: [String], in ids: [String], current: String,
                            next: Bool, limit: Int = maximumQueue) -> QueueBatchPlan? {
        guard limit > 0, ids.count <= maximumQueue, Set(ids).count == ids.count,
              ids.allSatisfy({ !$0.isEmpty }), ids.contains(current) else { return nil }
        let existing = Set(ids)
        var selected = Set<String>()
        var accepted: [String] = []
        var skipped = 0, overLimit = 0, count = ids.count
        for (index, id) in candidates.enumerated() {
            if index >= maximumBatch { overLimit += 1; continue }
            guard !id.isEmpty, id != current, selected.insert(id).inserted else { skipped += 1; continue }
            if !existing.contains(id) {
                guard count < limit else { overLimit += 1; continue }
                count += 1
            }
            accepted.append(id)
        }
        let acceptedIDs = Set(accepted)
        var result = ids.filter { !acceptedIDs.contains($0) }
        if next, let index = result.firstIndex(of: current) {
            result.insert(contentsOf: accepted, at: index + 1)
        } else { result.append(contentsOf: accepted) }
        return QueueBatchPlan(result: result, accepted: accepted, skipped: skipped, overLimit: overLimit)
    }
}

struct InitialQueuePlan {
    let ids: [String]
    let duplicates: Int
    let invalid: Int
    let omitted: Int
}

extension QueueRules {
    /// Giữ thứ tự các ID khác nhau; luôn dành chỗ cho bài người dùng chọn.
    static func initialQueue(_ input: [String], current: String, limit: Int = maximumQueue) -> InitialQueuePlan? {
        guard !current.isEmpty, limit > 0 else { return nil }
        var seen = Set<String>()
        var result: [String] = []
        var duplicates = 0, invalid = 0, omitted = 0
        var currentIncluded = false
        for id in input {
            guard !id.isEmpty else { invalid += 1; continue }
            guard seen.insert(id).inserted else { duplicates += 1; continue }
            if result.count < limit {
                result.append(id)
                if id == current { currentIncluded = true }
            } else { omitted += 1 }
        }
        if !currentIncluded {
            if result.count == limit { result.removeLast(); omitted += 1 }
            // Bài nằm ngoài danh sách được đặt đầu, như hành vi phát trước đây.
            if seen.contains(current) { result.append(current); omitted -= 1 }
            else { result.insert(current, at: 0) }
        }
        return InitialQueuePlan(ids: result, duplicates: duplicates, invalid: invalid, omitted: omitted)
    }
}
