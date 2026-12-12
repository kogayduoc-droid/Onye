import Foundation

enum SleepTimerPolicy {
    static let maximumMinutes = 720
    // Có chênh lệch DST; không chọn mốc vượt quá 27 giờ.
    static let maximumClockInterval: TimeInterval = 27 * 3_600

    static func nextClockDeadline(hour: Int, minute: Int, now: Date, calendar: Calendar) -> Date? {
        guard (0...23).contains(hour), (0...59).contains(minute), now.timeIntervalSinceReferenceDate.isFinite else { return nil }
        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        components.second = 0
        guard let next = calendar.nextDate(after: now, matching: components, matchingPolicy: .nextTime,
                                           repeatedTimePolicy: .first, direction: .forward),
              validDeadline(next, now: now) else { return nil }
        return next
    }

    static func validDeadline(_ deadline: Date, now: Date) -> Bool {
        let interval = deadline.timeIntervalSince(now)
        return interval.isFinite && interval > 0 && interval <= maximumClockInterval
    }
    static func minutes(from input: String) -> Int? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.utf8.count <= 3,
              trimmed.utf8.allSatisfy({ (48...57).contains($0) }),
              let value = Int(trimmed), (1...maximumMinutes).contains(value) else { return nil }
        return value
    }
    static let maximumTracks = 100
    static func tracks(from input: String) -> Int? {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.utf8.count <= 3,
              value.utf8.allSatisfy({ (48...57).contains($0) }),
              let count = Int(value), (1...maximumTracks).contains(count) else { return nil }
        return count
    }
    static func afterNaturalEnd(remaining: Int) -> Int? {
        guard (1...maximumTracks).contains(remaining), remaining > 1 else { return nil }
        return remaining - 1
    }

    static func seconds(minutes: Int) -> TimeInterval? {
        guard (1...maximumMinutes).contains(minutes) else { return nil }
        return TimeInterval(minutes * 60)
    }
    static func hasExpired(_ deadline: Date?, now: Date) -> Bool {
        guard let deadline = deadline else { return false }
        return now >= deadline
    }
    static func remainingLabel(until deadline: Date, now: Date) -> String {
        let remaining = deadline.timeIntervalSince(now)
        guard remaining.isFinite, remaining > 0 else { return "Đến hạn dừng" }
        let capped = min(remaining, maximumClockInterval)
        let seconds = Int(ceil(capped))
        let hours = seconds / 3_600, minutes = (seconds % 3_600) / 60, rest = seconds % 60
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
    }
}
