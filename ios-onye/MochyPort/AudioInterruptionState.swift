import Foundation

/// Chỉ khôi phục một lần sau began hợp lệ; mọi lệnh dừng/đổi bài đều hủy ý định cũ.
struct AudioInterruptionState {
    private(set) var active = false
    private(set) var resumeCandidate = false

    @discardableResult
    mutating func begin(wasPlaying: Bool) -> Bool {
        guard !active else { return false }
        active = true
        resumeCandidate = wasPlaying
        return true
    }

    mutating func invalidateResume() { resumeCandidate = false }

    mutating func end(systemAllowsResume: Bool, sleepExpired: Bool) -> Bool {
        let resume = active && resumeCandidate && systemAllowsResume && !sleepExpired
        active = false
        resumeCandidate = false
        return resume
    }

    mutating func reset() {
        active = false
        resumeCandidate = false
    }
}
