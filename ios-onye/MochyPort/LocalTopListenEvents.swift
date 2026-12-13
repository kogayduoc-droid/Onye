import Foundation

/// Bảng xếp hạng chỉ dùng các sự kiện cục bộ đang được lưu.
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

enum LocalTopListenMetric: String, CaseIterable, Identifiable {
    case plays = "Số lượt", time = "Thời gian ước tính"
    var id: String { rawValue }
}

struct LocalTopListenRow: Equatable, Identifiable {
    let id: String
    let count: Int
    var measuredSeconds: Double = 0
    var measuredEvents: Int = 0
}

struct LocalTopListenRanking {
    let rows: [LocalTopListenRow]
    let skippedEvents: Int
    let futureEvents: Int
    let hiddenSongs: Int
    let unknownDurationEvents: Int
}

enum LocalTopListenEvents {
    static let maximumSongs = 100

    /// Không dùng giới hạn top 100 cho sắp xếp playlist; không coi lượt cũ thiếu thời gian là 0.
    static func measuredTotals(_ events: [LocalListenEvent], now: Double) -> [String: Double]? {
        guard LocalListenEvents.valid(events), now.isFinite,
              (0...LocalLastListens.maximumTimestamp).contains(now) else { return nil }
        var totals: [String: Double] = [:]
        for event in events where event.timestamp <= now {
            guard let seconds = event.listenedSeconds else { continue }
            totals[event.filename, default: 0] += seconds
        }
        return totals
    }

    /// Mốc tính theo giây trượt: (bắt đầu, hiện tại], không phải ngày lịch.
    static func rank(_ events: [LocalListenEvent], period: LocalTopListenPeriod, now: Double,
                     available: Set<String>, metric: LocalTopListenMetric = .plays) -> LocalTopListenRanking? {
        guard LocalListenEvents.valid(events), now.isFinite,
              (0...LocalLastListens.maximumTimestamp).contains(now) else { return nil }
        var rows: [String: LocalTopListenRow] = [:]
        var skipped = 0, future = 0, unknown = 0
        let start = period.seconds.map { now - $0 }
        for event in events {
            if event.timestamp > now { future += 1; continue }
            if let start = start, event.timestamp <= start { continue }
            guard available.contains(event.filename) else { skipped += 1; continue }
            var row = rows[event.filename] ?? LocalTopListenRow(id: event.filename, count: 0)
            row = LocalTopListenRow(id: row.id, count: row.count + 1,
                                    measuredSeconds: row.measuredSeconds + (event.listenedSeconds ?? 0),
                                    measuredEvents: row.measuredEvents + (event.listenedSeconds == nil ? 0 : 1))
            rows[event.filename] = row
            if event.listenedSeconds == nil { unknown += 1 }
        }
        let sorted = rows.values.filter { metric == .plays || $0.measuredEvents > 0 }.sorted { a, b in
            if metric == .time, a.measuredSeconds != b.measuredSeconds { return a.measuredSeconds > b.measuredSeconds }
            if metric == .plays, a.count != b.count { return a.count > b.count }
            let order = a.id.localizedStandardCompare(b.id)
            return order == .orderedSame ? a.id < b.id : order == .orderedAscending
        }
        return LocalTopListenRanking(rows: Array(sorted.prefix(maximumSongs)), skippedEvents: skipped,
            futureEvents: future, hiddenSongs: max(0, sorted.count - maximumSongs), unknownDurationEvents: unknown)
    }
}
