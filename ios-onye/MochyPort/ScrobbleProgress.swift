import Foundation

/// Đếm thời gian nghe thực tế xấp xỉ, không dùng vị trí tua làm thời gian nghe.
struct ScrobbleProgress {
    private(set) var listened: TimeInterval = 0
    private(set) var sentNowPlaying = false
    private(set) var sentSubmission = false
    private var previousTick: TimeInterval?
    private var previousPlaying = false

    mutating func interrupt() { previousTick = nil; previousPlaying = false }

    mutating func tick(now: TimeInterval, playing: Bool, duration: TimeInterval) -> (nowPlaying: Bool, submit: Bool) {
        guard now.isFinite, now >= 0 else { interrupt(); return (false, false) }
        if playing, previousPlaying, let previous = previousTick, now >= previous {
            // Giới hạn mỗi khoảng để không tính khoảng bị treo/ngủ là nghe nhạc.
            listened += min(now - previous, 2)
        }
        previousTick = now
        previousPlaying = playing
        let announce = playing && !sentNowPlaying
        if announce { sentNowPlaying = true }
        let eligible = duration.isFinite && duration >= 30 && listened >= min(duration / 2, 240)
        let submit = playing && eligible && !sentSubmission
        if submit { sentSubmission = true }
        return (announce, submit)
    }
}
