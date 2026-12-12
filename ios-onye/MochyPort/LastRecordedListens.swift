import Foundation

/// Một mốc ghi lượt gần nhất cho mỗi bài, không phải toàn bộ sự kiện nghe.
struct LastRecordedListen: Equatable {
    let id: String
    let timestamp: Double
}

struct LastRecordedDay: Identifiable {
    let day: Date
    let entries: [LastRecordedListen]
    var id: Date { day }
}

enum LastRecordedListens {
    static let maximumEntries = LocalPlayCounts.maximumEntries

    /// Chỉ nhận ID hiện diện duy nhất trong thư viện; ID lặp bị bỏ qua để tránh phát nhầm.
    static func days(availableIDs: [String], timestamps: [String: Double], calendar: Calendar) -> [LastRecordedDay]? {
        guard availableIDs.count <= maximumEntries, timestamps.count <= maximumEntries else { return nil }
        var unique = Set<String>()
        var ambiguous = Set<String>()
        for id in availableIDs {
            if !unique.insert(id).inserted { ambiguous.insert(id) }
        }
        let entries = timestamps.compactMap { id, timestamp -> LastRecordedListen? in
            guard !id.isEmpty, id.utf8.count <= 2_000, unique.contains(id), !ambiguous.contains(id),
                  timestamp.isFinite, (0...LocalLastListens.maximumTimestamp).contains(timestamp) else { return nil }
            return LastRecordedListen(id: id, timestamp: timestamp)
        }.sorted {
            $0.timestamp == $1.timestamp ? $0.id < $1.id : $0.timestamp > $1.timestamp
        }
        var result: [LastRecordedDay] = []
        var currentDay: Date?
        var current: [LastRecordedListen] = []
        for entry in entries {
            let day = calendar.startOfDay(for: Date(timeIntervalSince1970: entry.timestamp))
            if let previous = currentDay, previous != day {
                result.append(LastRecordedDay(day: previous, entries: current))
                current = []
            }
            currentDay = day
            current.append(entry)
        }
        if let day = currentDay { result.append(LastRecordedDay(day: day, entries: current)) }
        return result
    }
}
