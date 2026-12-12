import Foundation

enum ListenEventRange: String, CaseIterable, Identifiable {
    case all = "Tất cả", today = "Hôm nay", sevenDays = "7 ngày", thirtyDays = "30 ngày"
    var id: String { rawValue }
    var dayCount: Int? {
        switch self {
        case .all: return nil
        case .today: return 1
        case .sevenDays: return 7
        case .thirtyDays: return 30
        }
    }
}

struct LocalListenEventDay: Identifiable {
    let day: Date
    let events: [LocalListenEvent]
    var id: Date { day }
}

enum LocalListenEventBrowse {
    /// Khoảng ngày tính theo lịch/múi giờ; lọc ngắn không tính tương lai.
    static func groups(_ events: [LocalListenEvent], range: ListenEventRange, now: Date, calendar: Calendar) -> [LocalListenEventDay]? {
        guard LocalListenEvents.valid(events), now.timeIntervalSince1970.isFinite,
              (0...LocalLastListens.maximumTimestamp).contains(now.timeIntervalSince1970) else { return nil }
        var bounds: (Date, Date)?
        if let count = range.dayCount {
            let today = calendar.startOfDay(for: now)
            guard let start = calendar.date(byAdding: .day, value: -(count - 1), to: today),
                  let end = calendar.date(byAdding: .day, value: 1, to: today), start < end else { return nil }
            bounds = (start, end)
        }
        let included = events.filter { event in
            guard let (start, end) = bounds else { return true }
            let date = Date(timeIntervalSince1970: event.timestamp)
            return date >= start && date < end
        }
        let grouped = Dictionary(grouping: included) { calendar.startOfDay(for: Date(timeIntervalSince1970: $0.timestamp)) }
        return grouped.keys.sorted(by: >).map { day in
            let rows = (grouped[day] ?? []).sorted {
                $0.timestamp == $1.timestamp ? $0.id.uuidString < $1.id.uuidString : $0.timestamp > $1.timestamp
            }
            return LocalListenEventDay(day: day, events: rows)
        }
    }
}

enum LocalListenEventCSV {
    static let maximumBytes = 5_000_000
    /// Chỉ tên tệp và thời điểm UTC; không phải backup có thể khôi phục.
    static func encode(_ events: [LocalListenEvent]) -> Data? {
        guard LocalListenEvents.valid(events) else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var data = Data([0xef, 0xbb, 0xbf])
        data.append(Data("ten_tep,ghi_nhan_UTC\r\n".utf8))
        for event in events {
            let time = formatter.string(from: Date(timeIntervalSince1970: event.timestamp))
            let row = Data(([ListeningReport.cell(event.filename), ListeningReport.cell(time)].joined(separator: ",") + "\r\n").utf8)
            guard row.count <= maximumBytes - data.count else { return nil }
            data.append(row)
        }
        return data
    }
}
