import Foundation

/// Chỉ xếp hạng theo số sự kiện cục bộ đang được lưu, không phải tổng thời gian nghe Android.
enum LocalTopListenPeriod: String, CaseIterable, Identifiable {
    case all = "Mọi lượt đang lưu", day = "24 giờ", week = "7 ngày", month = "30 ngày", year = "365 ngày"
    var id: String { rawValue }
    var seconds: Double? {
        switch self {
        case .all: return nil
        case .day: return 86_400
        case .week: return 7 * 86_400
        case .month: return 30 * 86_400
        case .year: return 365 * 86_400
        }
    }
}

struct LocalTopListenRow: Equatable, Identifiable {
    let id: String
    let count: Int
}

struct LocalTopListenRanking {
    let rows: [LocalTopListenRow]
    let skippedEvents: Int
    let futureEvents: Int
    let hiddenSongs: Int
}

enum LocalTopListenEvents {
    static let maximumSongs = 100

    /// Mốc tính theo giây trượt: (bắt đầu, hiện tại], không phải ngày lịch.
    static func rank(_ events: [LocalListenEvent], period: LocalTopListenPeriod, now: Double,
                     available: Set<String>) -> LocalTopListenRanking? {
        guard LocalListenEvents.valid(events), now.isFinite,
              (0...LocalLastListens.maximumTimestamp).contains(now) else { return nil }
        var counts: [String: Int] = [:]
        var skipped = 0, future = 0
        let start = period.seconds.map { now - $0 }
        for event in events {
            if event.timestamp > now { future += 1; continue }
            if let start = start, event.timestamp <= start { continue }
            guard available.contains(event.filename) else { skipped += 1; continue }
            counts[event.filename, default: 0] += 1
        }
        let sorted = counts.map { LocalTopListenRow(id: $0.key, count: $0.value) }.sorted { a, b in
            if a.count != b.count { return a.count > b.count }
            let order = a.id.localizedStandardCompare(b.id)
            return order == .orderedSame ? a.id < b.id : order == .orderedAscending
        }
        return LocalTopListenRanking(rows: Array(sorted.prefix(maximumSongs)), skippedEvents: skipped,
                                     futureEvents: future, hiddenSongs: max(0, sorted.count - maximumSongs))
    }
}
