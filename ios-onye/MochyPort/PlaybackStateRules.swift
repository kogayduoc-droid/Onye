import Foundation

enum AuxiliarySeekKind { case bookmark, loop }

enum PlaybackStateRules {
    static func matchesAuxiliarySeek(_ kind: AuxiliarySeekKind, token: UUID, bookmark: UUID?, loop: UUID?) -> Bool {
        switch kind {
        case .bookmark: return bookmark == token
        case .loop: return loop == token
        }
    }
    static func showBuffering(requestedPlayback: Bool, waitingForData: Bool) -> Bool {
        requestedPlayback && waitingForData
    }

    static func shouldRestartAtEnd(position: Double, duration: Double) -> Bool {
        position.isFinite && duration.isFinite && duration > 0 && position >= max(0, duration - 0.1)
    }

    static func restorationTarget(_ position: Double, duration: Double?) -> Double {
        let safe = PlaybackSnapshotRules.position(position)
        guard let duration = duration, duration.isFinite, duration > 0 else { return safe }
        return min(safe, duration)
    }

    static func canCapturePosition(restorationPending: Bool, bookmarkPending: Bool, loopPending: Bool) -> Bool {
        !restorationPending && !bookmarkPending && !loopPending
    }

    static func resumeAfterSeek(waiting: Bool, requested: Bool, finished: Bool) -> Bool {
        waiting && requested && finished
    }

    static func observedPosition(_ seconds: Double?) -> Double {
        guard let seconds = seconds, seconds.isFinite else { return 0 }
        return max(0, seconds)
    }

    /// Một yêu cầu tua không hợp lệ không làm thay đổi trạng thái phát.
    static func manualSeekTarget(_ seconds: Double, duration: Double) -> Double? {
        guard seconds.isFinite else { return nil }
        return restorationTarget(seconds, duration: duration)
    }

    static func safeResumePosition(_ position: Double) -> Double {
        PlaybackSnapshotRules.position(position)
    }
}
