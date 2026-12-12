import Foundation

/// Quản lý lịch sử và các bài chưa phát trong một chu kỳ ngẫu nhiên.
struct ShuffleNavigator {
    private(set) var history: [String] = []
    private(set) var remaining: [String] = []
    private(set) var priority: [String] = []
    private var knownIDs: Set<String> = []
    // Giới hạn lịch sử để nghe lặp nhiều ngày không tăng bộ nhớ vô hạn.
    static let maximumHistory = 10_000

    mutating func reset(queue: [String], current: String) {
        knownIDs = Set(queue)
        history = [current]
        priority = []
        remaining = queue.filter { $0 != current }.shuffled()
    }

    mutating func next(queue: [String], current: String, repeatAll: Bool) -> String? {
        let ids = Set(queue)
        guard ids.contains(current) else { return nil }
        synchronize(queue: queue, current: current)
        let result: String
        if !priority.isEmpty {
            result = priority.removeFirst()
            remaining.removeAll { $0 == result }
        } else {
            if remaining.isEmpty {
                guard repeatAll else { return nil }
                remaining = queue.filter { $0 != current }.shuffled()
                if remaining.isEmpty { return current }
            }
            guard let selected = remaining.popLast() else { return nil }
            result = selected
        }
        history.append(result)
        if history.count > Self.maximumHistory { history.removeFirst(history.count - Self.maximumHistory) }
        return result
    }

    /// Ưu tiên một bài cho lần Tiếp theo, kể cả khi đang phát ngẫu nhiên.
    mutating func prioritize(_ target: String, queue: [String], current: String) {
        guard target != current, queue.contains(current), queue.contains(target) else { return }
        synchronize(queue: queue, current: current)
        remaining.removeAll { $0 == target }
        priority.removeAll { $0 == target }
        priority.insert(target, at: 0)
    }

    /// Đặt bài ở cuối phần còn lại của chu kỳ hiện tại.
    mutating func enqueueLast(_ target: String, queue: [String], current: String) {
        guard target != current, queue.contains(current), queue.contains(target) else { return }
        synchronize(queue: queue, current: current)
        priority.removeAll { $0 == target }
        remaining.removeAll { $0 == target }
        remaining.insert(target, at: 0)
    }

    /// Nhiều bài phát tiếp theo theo đúng thứ tự lựa chọn; chỉ đồng bộ hàng đợi một lần.
    mutating func prioritizeMany(_ targets: [String], queue: [String], current: String) {
        guard queue.contains(current) else { return }
        synchronize(queue: queue, current: current)
        let valid = Set(queue)
        var seen = Set<String>()
        let chosen = targets.filter { $0 != current && valid.contains($0) && seen.insert($0).inserted }
        let selected = Set(chosen)
        remaining.removeAll { selected.contains($0) }
        priority.removeAll { selected.contains($0) }
        priority.insert(contentsOf: chosen, at: 0)
    }

    /// Đặt nhiều bài cuối chu kỳ; popLast sẽ lấy chúng theo đúng thứ tự lựa chọn.
    mutating func enqueueLastMany(_ targets: [String], queue: [String], current: String) {
        guard queue.contains(current) else { return }
        synchronize(queue: queue, current: current)
        let valid = Set(queue)
        var seen = Set<String>()
        let chosen = targets.filter { $0 != current && valid.contains($0) && seen.insert($0).inserted }
        let selected = Set(chosen)
        priority.removeAll { selected.contains($0) }
        remaining.removeAll { selected.contains($0) }
        remaining.insert(contentsOf: chosen.reversed(), at: 0)
    }

    private mutating func synchronize(queue: [String], current: String) {
        let ids = Set(queue)
        if history.last != current { reset(queue: queue, current: current) }
        if knownIDs != ids {
            history = history.filter { ids.contains($0) }
            remaining = remaining.filter { ids.contains($0) && $0 != current }
            priority = priority.filter { ids.contains($0) && $0 != current }
            let seen = Set(history).union(remaining).union(priority)
            remaining.append(contentsOf: queue.filter { !seen.contains($0) }.shuffled())
            knownIDs = ids
        }
    }

    mutating func previous(current: String, queue: [String]) -> String? {
        let valid = Set(queue)
        guard history.last == current else { return nil }
        while history.count > 1 {
            let removed = history.removeLast()
            if valid.contains(removed) {
                remaining.removeAll { $0 == removed }
                priority.removeAll { $0 == removed }
                priority.insert(removed, at: 0)
            }
            if let candidate = history.last, valid.contains(candidate) { return candidate }
        }
        return nil
    }
}
