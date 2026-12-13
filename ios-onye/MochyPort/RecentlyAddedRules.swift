import Foundation

/// Dựa trên ngày tạo filesystem, không phải mốc nhập chính xác hay lịch sử gốc Android.
enum RecentlyAddedBucket: Hashable {
    case future, today, yesterday, thisWeek, lastWeek, month(Int, Int), unknown
}

/// Bộ lọc dựa trên các nhóm ngày hiển thị, không giả là thời điểm nhập.
enum RecentlyAddedFilter: String, CaseIterable, Identifiable {
    case all, today, yesterday, thisWeek, lastWeek, older, future, unknown
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "Tất cả"
        case .today: return "Hôm nay"
        case .yesterday: return "Hôm qua"
        case .thisWeek: return "Các ngày khác tuần này"
        case .lastWeek: return "Tuần trước"
        case .older: return "Ngày cũ hơn"
        case .future: return "Ngày tương lai"
        case .unknown: return "Không rõ ngày"
        }
    }
    func includes(_ bucket: RecentlyAddedBucket) -> Bool {
        switch (self, bucket) {
        case (.all, _), (.today, .today), (.yesterday, .yesterday), (.thisWeek, .thisWeek),
             (.lastWeek, .lastWeek), (.older, .month), (.future, .future), (.unknown, .unknown): return true
        default: return false
        }
    }
}

enum RecentlyAddedRules {
    static func calendar(timeZone: TimeZone = .current) -> Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = timeZone
        value.firstWeekday = 2
        value.minimumDaysInFirstWeek = 4
        return value
    }

    static func bucket(_ date: Date?, now: Date, calendar: Calendar) -> RecentlyAddedBucket {
        guard let date = date, date.timeIntervalSince1970.isFinite,
              (-62_135_596_800...253_402_300_799).contains(date.timeIntervalSince1970),
              now.timeIntervalSince1970.isFinite else { return .unknown }
        let today = calendar.startOfDay(for: now)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
              let yesterday = calendar.date(byAdding: .day, value: -1, to: today),
              let currentWeek = calendar.dateInterval(of: .weekOfYear, for: today),
              let lastWeek = calendar.date(byAdding: .day, value: -7, to: currentWeek.start) else { return .unknown }
        if date >= tomorrow { return .future }
        if date >= today { return .today }
        if date >= yesterday { return .yesterday }
        if date >= currentWeek.start { return .thisWeek }
        if date >= lastWeek { return .lastWeek }
        let components = calendar.dateComponents([.year, .month], from: date)
        guard let year = components.year, let month = components.month, (1...12).contains(month) else { return .unknown }
        return .month(year, month)
    }

    /// Chỉ đổi ngày gốc khi qua ngày hoặc đổi múi giờ, tránh dựng lại danh sách mỗi phút.
    static func needsRefresh(reference: Date, current: Date, referenceTimeZone: TimeZone, currentTimeZone: TimeZone) -> Bool {
        guard referenceTimeZone == currentTimeZone else { return true }
        return !calendar(timeZone: currentTimeZone).isDate(reference, inSameDayAs: current)
    }

    /// Ngày tạo tệp, không phải thời gian nhập vào thư viện Android.
    static func relativeCreationDate(_ date: Date?, now: Date, calendar: Calendar) -> String? {
        switch bucket(date, now: now, calendar: calendar) {
        case .unknown: return nil
        case .future: return "Ngày tạo trong tương lai"
        case .today: return "Tạo hôm nay"
        case .yesterday: return "Tạo hôm qua"
        default:
            guard let date = date,
                  let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                                     to: calendar.startOfDay(for: now)).day,
                  days > 0 else { return nil }
            return "Tạo \(days) ngày trước"
        }
    }

    static func less(_ lhs: RecentlyAddedBucket, _ rhs: RecentlyAddedBucket) -> Bool {
        func rank(_ value: RecentlyAddedBucket) -> Int {
            switch value {
            case .future: return 0
            case .today: return 1
            case .yesterday: return 2
            case .thisWeek: return 3
            case .lastWeek: return 4
            case .month: return 5
            case .unknown: return 6
            }
        }
        let a = rank(lhs), b = rank(rhs)
        if a != b { return a < b }
        if case let .month(ay, am) = lhs, case let .month(by, bm) = rhs {
            return ay != by ? ay > by : am > bm
        }
        return false
    }

    static func title(_ bucket: RecentlyAddedBucket) -> String {
        switch bucket {
        case .future: return "Ngày trong tương lai"
        case .today: return "Hôm nay"
        case .yesterday: return "Hôm qua"
        case .thisWeek: return "Tuần này"
        case .lastWeek: return "Tuần trước"
        case let .month(year, month): return "Tháng \(month), \(year)"
        case .unknown: return "Không rõ ngày tạo"
        }
    }
}
