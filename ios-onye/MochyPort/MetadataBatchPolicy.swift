import Foundation

/// Gom cập nhật để thư viện lớn không phải dựng lại giao diện cho từng tệp.
enum MetadataBatchPolicy {
    static func shouldFlush(count: Int, elapsed: TimeInterval, containsPlayingTrack: Bool) -> Bool {
        count > 0 && (count >= 12 || elapsed >= 0.25 || containsPlayingTrack)
    }
}

struct MetadataRefreshPlan {
    let ids: [String]
    let skipped: Int
    let overLimit: Int
}

extension MetadataBatchPolicy {
    static let maximumRefreshBatch = 1_000
    static func refreshPlan(candidates: [String], available: Set<String>) -> MetadataRefreshPlan {
        var seen = Set<String>(), accepted: [String] = []
        var skipped = 0, overLimit = 0
        for (index, id) in candidates.enumerated() {
            guard index < maximumRefreshBatch else { overLimit += 1; continue }
            guard !id.isEmpty, id.utf8.count <= 2_000, available.contains(id), seen.insert(id).inserted else { skipped += 1; continue }
            accepted.append(id)
        }
        return MetadataRefreshPlan(ids: accepted, skipped: skipped, overLimit: overLimit)
    }
}
