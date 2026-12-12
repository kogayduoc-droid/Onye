import Foundation

enum LocalBookmarks {
    static let maximumEntries = 50_000
    static let maximumSeconds: Double = 604_800
    static func isPositionValid(_ value: Double) -> Bool {
        value.isFinite && value >= 0 && value <= maximumSeconds
    }
    static func valid(_ values: [String: Double]) -> Bool {
        values.count <= maximumEntries && values.allSatisfy {
            !$0.key.isEmpty && $0.key.utf8.count <= 2_000 && isPositionValid($0.value)
        }
    }
    static func cleared(expected: [String: Double], current: [String: Double]) -> [String: Double]? {
        guard valid(expected), valid(current), current == expected else { return nil }
        return [:]
    }
    static func matchesOpenPosition(expected: Double, current: Double?) -> Bool {
        guard let current = current, isPositionValid(expected), isPositionValid(current) else { return false }
        return current == expected
    }
    static func currentTrackTarget(_ saved: Double?, duration: Double) -> Double? {
        guard let saved = saved, isPositionValid(saved), duration.isFinite, duration > 0, saved <= duration else { return nil }
        return saved
    }
    static func seekIsApproximate(requested: Double, actual: Double, tolerance: Double = 2) -> Bool {
        guard isPositionValid(requested), actual.isFinite, actual >= 0, tolerance.isFinite, tolerance >= 0 else { return true }
        return abs(actual - requested) > tolerance
    }
    static func setting(id: String, seconds: Double, in existing: [String: Double]) -> [String: Double]? {
        guard !id.isEmpty, id.utf8.count <= 2_000, isPositionValid(seconds),
              existing[id] != nil || existing.count < maximumEntries else { return nil }
        var values = existing
        values[id] = seconds
        return values
    }
}
