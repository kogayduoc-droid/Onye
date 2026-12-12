import Foundation

struct FavoriteBatchPlan {
    let result: Set<String>
    let changed: Int
    let unchanged: Int
    let unavailable: Int
    let overLimit: Int
}

enum FavoriteBatchPolicy {
    static let maximumBatch = 1_000
    static let maximumFavorites = 50_000

    static func apply(existing: Set<String>, candidates: [String], available: Set<String>,
                      favorite: Bool, limit: Int = maximumFavorites) -> FavoriteBatchPlan {
        var result = existing
        var seen = Set<String>()
        var changed = 0, unchanged = 0, unavailable = 0, overLimit = 0
        for (index, id) in candidates.enumerated() {
            guard index < maximumBatch else { overLimit += 1; continue }
            guard !id.isEmpty, id.utf8.count <= 2_000, available.contains(id) else { unavailable += 1; continue }
            guard seen.insert(id).inserted else { unchanged += 1; continue }
            if favorite {
                if result.contains(id) { unchanged += 1 }
                else if result.count >= max(0, limit) { overLimit += 1 }
                else { result.insert(id); changed += 1 }
            } else if result.remove(id) != nil { changed += 1 }
            else { unchanged += 1 }
        }
        return FavoriteBatchPlan(result: result, changed: changed, unchanged: unchanged,
                                 unavailable: unavailable, overLimit: overLimit)
    }
}
