import Foundation

enum SleepFadeRules {
    static func remaining(timerRemaining: TimeInterval?, sleepAfterTrack: Bool, duration: Double, position: Double, loopingSection: Bool) -> TimeInterval? {
        if let timerRemaining = timerRemaining { return timerRemaining }
        guard sleepAfterTrack, !loopingSection, duration.isFinite, duration > 0, position.isFinite else { return nil }
        return duration - position
    }

    /// Mức âm lượng tương đối trong 10 giây cuối; nil nghĩa là không có hẹn giờ hợp lệ.
    static func volume(enabled: Bool, remaining: TimeInterval?) -> Float {
        guard enabled, let seconds = remaining, seconds.isFinite else { return 1 }
        return Float(min(1, max(0, seconds / 10)))
    }
}
