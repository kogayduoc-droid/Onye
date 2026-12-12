import Foundation

enum BulkDownloadRules {
    /// Giữ thứ tự, chỉ tải một lần cho mỗi song ID và giới hạn số bài trong một lô.
    static func uniqueIndices(_ ids: [String], limit: Int) -> [Int] {
        guard limit > 0 else { return [] }
        var seen = Set<String>()
        var indices: [Int] = []
        for (index, id) in ids.enumerated() where seen.insert(id).inserted {
            indices.append(index)
            if indices.count == limit { break }
        }
        return indices
    }
}
