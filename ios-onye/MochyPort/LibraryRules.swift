import Foundation

/// Các quy tắc danh sách dùng chung cho thư viện cục bộ và nguồn máy chủ.
enum LibraryRules {
    static func unique<Element, Key: Hashable>(_ elements: [Element], key: (Element) -> Key) -> [Element] {
        var seen = Set<Key>()
        return elements.filter { seen.insert(key($0)).inserted }
    }

    /// Số lần xuất hiện trước đó, giúp phân biệt các bản sao trong một hàng đợi.
    static func occurrenceIndices<Key: Hashable>(_ ids: [Key]) -> [Int] {
        var counts: [Key: Int] = [:]
        return ids.map { id in
            let number = counts[id, default: 0]
            counts[id] = number + 1
            return number
        }
    }

    /// Di chuyển các bài hiện có theo chỉ số hiển thị, giữ các tham chiếu thiếu tại vị trí cũ.
    /// Index và destination không hợp lệ sẽ để nguyên danh sách, tránh hỏng dữ liệu.
    static func moveVisible(ids: [String], available: Set<String>, source: IndexSet, destination: Int) -> [String] {
        var visible = ids.filter { available.contains($0) }
        guard !source.isEmpty else { return ids }
        guard destination >= 0, destination <= visible.count,
              source.allSatisfy({ $0 >= 0 && $0 < visible.count }) else { return ids }
        let selected = source.map { visible[$0] }
        for index in source.reversed() { visible.remove(at: index) }
        let beforeDestination = source.filter { $0 < destination }.count
        let target = min(max(0, destination - beforeDestination), visible.count)
        visible.insert(contentsOf: selected, at: target)
        var iterator = visible.makeIterator()
        return ids.map { id in available.contains(id) ? (iterator.next() ?? id) : id }
    }
}
