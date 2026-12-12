import Foundation

enum PlaybackSnapshotRules {
    static let maximumQueue = 50_000
    static let maximumDataBytes = 10_000_000
    // Giới hạn an toàn cho CMTime ngay cả khi dữ liệu phiên bị hỏng.
    static let maximumPosition: Double = 7 * 24 * 60 * 60

    static func position(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), maximumPosition)
    }

    struct Preview {
        let currentID: String
        let queueIDs: [String]
        let missingCount: Int
        let duplicateCount: Int
        let droppedForLimit: Int
        let position: Double
        let shuffle: Bool
        let repeatMode: Int
    }

    static func preview(_ snapshot: PlaybackSnapshot, available: Set<String>) -> Preview? {
        guard !snapshot.currentID.isEmpty, available.contains(snapshot.currentID) else { return nil }
        var seen = Set<String>()
        var missing = 0, duplicate = 0, validUnique = 0
        for id in snapshot.queueIDs {
            guard available.contains(id) else { missing += 1; continue }
            guard seen.insert(id).inserted else { duplicate += 1; continue }
            validUnique += 1
        }
        let restored = queue(snapshot.queueIDs, current: snapshot.currentID, available: available)
        let availableInQueue = validUnique + (seen.contains(snapshot.currentID) ? 0 : 1)
        return Preview(currentID: snapshot.currentID, queueIDs: restored, missingCount: missing,
                       duplicateCount: duplicate, droppedForLimit: max(0, availableInQueue - restored.count),
                       position: position(snapshot.position), shuffle: snapshot.shuffle,
                       repeatMode: max(0, min(snapshot.repeatMode, 2)))
    }

    /// Chỉ giữ các ID còn hợp lệ, bỏ trùng và bảo đảm luôn có bài hiện tại.
    static func queue(_ ids: [String], current: String, available: Set<String>, limit: Int = maximumQueue) -> [String] {
        guard limit > 0, available.contains(current) else { return [] }
        var seen = Set<String>()
        var result: [String] = []
        for id in ids where available.contains(id) && seen.insert(id).inserted {
            result.append(id)
            if result.count == limit { break }
        }
        if !seen.contains(current) {
            if result.count == limit { result.removeLast() }
            result.insert(current, at: 0)
        }
        return result
    }
}
