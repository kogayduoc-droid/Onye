import Foundation

enum PlaybackJumpPolicy {
    static let supportedIntervals: [Int] = [5, 10, 15, 30, 60]
    static let defaultInterval = 15
    static func interval(_ value: Int) -> Int { supportedIntervals.contains(value) ? value : defaultInterval }

    static func target(position: Double, duration: Double, seconds: Double) -> Double? {
        guard position.isFinite, duration.isFinite, seconds.isFinite,
              position >= 0, duration > 0 else { return nil }
        let result = position + seconds
        guard result.isFinite else { return nil }
        return min(max(result, 0), duration)
    }
}
