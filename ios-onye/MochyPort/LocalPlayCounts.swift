import Foundation

enum LocalListenFilter: String, CaseIterable, Identifiable {
    case all = "Tất cả lượt nghe", recorded = "Đã ghi lượt nghe", unrecorded = "Chưa ghi lượt nghe"
    var id: String { rawValue }
    func matches(count: Int) -> Bool {
        switch self {
        case .all: return true
        case .recorded: return count > 0
        case .unrecorded: return count <= 0
        }
    }
}

enum LocalPlayCounts {
    static let maximumEntries = 50_000
    static let maximumCount = 1_000_000_000

    static func valid(_ counts: [String: Int]) -> Bool {
        counts.count <= maximumEntries && counts.allSatisfy {
            !$0.key.isEmpty && $0.key.utf8.count <= 2_000 && (1...maximumCount).contains($0.value)
        }
    }

    static func increment(_ id: String, counts: inout [String: Int]) {
        guard !id.isEmpty, id.utf8.count <= 2_000,
              counts[id] != nil || counts.count < maximumEntries else { return }
        let old = max(0, min(counts[id] ?? 0, maximumCount))
        counts[id] = old < maximumCount ? old + 1 : maximumCount
    }

    static func rankedIDs(available: [String], counts: [String: Int]) -> [String] {
        available.filter { (counts[$0] ?? 0) > 0 }.sorted {
            let left = counts[$0] ?? 0, right = counts[$1] ?? 0
            if left != right { return left > right }
            let comparison = $0.localizedStandardCompare($1)
            return comparison == .orderedSame ? $0 < $1 : comparison == .orderedAscending
        }
    }
}

/// Thời điểm ghi lượt nghe đủ điều kiện, giây Unix; không phải lúc bắt đầu phát.
enum LocalLastListens {
    static let maximumTimestamp: Double = 253_402_300_799
    static func valid(_ values: [String: Double]) -> Bool {
        values.count <= LocalPlayCounts.maximumEntries && values.allSatisfy {
            !$0.key.isEmpty && $0.key.utf8.count <= 2_000 && $0.value.isFinite && (0...maximumTimestamp).contains($0.value)
        }
    }
    static func record(_ id: String, at timestamp: Double, values: inout [String: Double]) {
        guard !id.isEmpty, id.utf8.count <= 2_000, timestamp.isFinite,
              (0...maximumTimestamp).contains(timestamp),
              values[id] != nil || values.count < LocalPlayCounts.maximumEntries else { return }
        values[id] = timestamp
    }
}

struct LocalStatisticsRemoval {
    let counts: [String: Int]
    let lastListens: [String: Double]
    let removed: Int
    let skipped: Int
    let overLimit: Int
}

enum LocalStatisticsPolicy {
    static let maximumBatch = 1_000
    static func remove(ids: [String], counts: [String: Int], lastListens: [String: Double]) -> LocalStatisticsRemoval {
        var newCounts = counts, newTimes = lastListens, seen = Set<String>()
        var removed = 0, skipped = 0, overLimit = 0
        for (index, id) in ids.enumerated() {
            guard index < maximumBatch else { overLimit += 1; continue }
            guard seen.insert(id).inserted else { skipped += 1; continue }
            let hadCount = newCounts.removeValue(forKey: id) != nil
            let hadTime = newTimes.removeValue(forKey: id) != nil
            if hadCount || hadTime { removed += 1 } else { skipped += 1 }
        }
        return LocalStatisticsRemoval(counts: newCounts, lastListens: newTimes,
                                      removed: removed, skipped: skipped, overLimit: overLimit)
    }
}
