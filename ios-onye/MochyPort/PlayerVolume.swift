import Foundation

enum PlayerVolumePolicy {
    static func percentage(_ raw: Int?) -> Int {
        guard let raw = raw else { return 100 }
        return min(100, max(0, raw))
    }

    /// AVPlayer volume là hệ số tương đối, không điều chỉnh âm lượng hệ thống.
    static func combined(userPercent: Int, replayGain: Float, fade: Float) -> Float {
        let user = Float(percentage(userPercent)) / 100
        func validFactor(_ value: Float) -> Float {
            guard value.isFinite else { return 1 }
            return min(1, max(0, value))
        }
        return user * validFactor(replayGain) * validFactor(fade)
    }
}
