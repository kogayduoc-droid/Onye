import XCTest
@testable import Onye

final class PlaybackStateRulesTests: XCTestCase {
    func testBufferingOnlyWhenPlaybackRequested() {
        XCTAssertTrue(PlaybackStateRules.showBuffering(requestedPlayback: true, waitingForData: true))
        XCTAssertFalse(PlaybackStateRules.showBuffering(requestedPlayback: false, waitingForData: true))
        XCTAssertFalse(PlaybackStateRules.showBuffering(requestedPlayback: true, waitingForData: false))
    }
    func testPositionCannotBeCapturedDuringPendingSeek() {
        XCTAssertTrue(PlaybackStateRules.canCapturePosition(restorationPending: false, bookmarkPending: false, loopPending: false))
        XCTAssertFalse(PlaybackStateRules.canCapturePosition(restorationPending: true, bookmarkPending: false, loopPending: false))
        XCTAssertFalse(PlaybackStateRules.canCapturePosition(restorationPending: false, bookmarkPending: true, loopPending: false))
        XCTAssertFalse(PlaybackStateRules.canCapturePosition(restorationPending: false, bookmarkPending: false, loopPending: true))
    }
    func testAuxiliarySeekTimeoutRequiresMatchingKindAndToken() {
        let first = UUID(), newer = UUID()
        XCTAssertTrue(PlaybackStateRules.matchesAuxiliarySeek(.bookmark, token: first, bookmark: first, loop: nil))
        XCTAssertFalse(PlaybackStateRules.matchesAuxiliarySeek(.bookmark, token: first, bookmark: newer, loop: nil))
        XCTAssertFalse(PlaybackStateRules.matchesAuxiliarySeek(.bookmark, token: first, bookmark: nil, loop: first))
        XCTAssertTrue(PlaybackStateRules.matchesAuxiliarySeek(.loop, token: first, bookmark: nil, loop: first))
        XCTAssertFalse(PlaybackStateRules.matchesAuxiliarySeek(.loop, token: first, bookmark: nil, loop: nil))
        XCTAssertFalse(PlaybackStateRules.matchesAuxiliarySeek(.loop, token: first, bookmark: first, loop: newer))
    }
    func testDeferredResumeOnlyIfStillRequestedAndSeekSucceeded() {
        XCTAssertTrue(PlaybackStateRules.resumeAfterSeek(waiting: true, requested: true, finished: true))
        XCTAssertFalse(PlaybackStateRules.resumeAfterSeek(waiting: true, requested: false, finished: true))
        XCTAssertFalse(PlaybackStateRules.resumeAfterSeek(waiting: true, requested: true, finished: false))
        XCTAssertFalse(PlaybackStateRules.resumeAfterSeek(waiting: false, requested: true, finished: true))
    }
    func testObservedPositionForFailures() {
        XCTAssertEqual(PlaybackStateRules.observedPosition(nil), 0)
        XCTAssertEqual(PlaybackStateRules.observedPosition(.nan), 0)
        XCTAssertEqual(PlaybackStateRules.observedPosition(-5), 0)
        XCTAssertEqual(PlaybackStateRules.observedPosition(15.5), 15.5)
    }
    func testManualSeekValidatesAndClampsKnownDuration() {
        XCTAssertNil(PlaybackStateRules.manualSeekTarget(.nan, duration: 60))
        XCTAssertNil(PlaybackStateRules.manualSeekTarget(.infinity, duration: 60))
        XCTAssertEqual(PlaybackStateRules.manualSeekTarget(-5, duration: 60), 0)
        XCTAssertEqual(PlaybackStateRules.manualSeekTarget(90, duration: 60), 60)
        XCTAssertEqual(PlaybackStateRules.manualSeekTarget(90, duration: 0), 90)
        XCTAssertEqual(PlaybackStateRules.manualSeekTarget(Double.greatestFiniteMagnitude, duration: .nan), PlaybackSnapshotRules.maximumPosition)
    }
    func testRetryPositionIsFiniteAndNonnegative() {
        XCTAssertEqual(PlaybackStateRules.safeResumePosition(.nan), 0)
        XCTAssertEqual(PlaybackStateRules.safeResumePosition(.infinity), 0)
        XCTAssertEqual(PlaybackStateRules.safeResumePosition(-1), 0)
        XCTAssertEqual(PlaybackStateRules.safeResumePosition(13.5), 13.5)
        XCTAssertEqual(PlaybackStateRules.safeResumePosition(Double.greatestFiniteMagnitude), PlaybackSnapshotRules.maximumPosition)
    }
    func testRestartOnlyAtKnownEnd() {
        XCTAssertTrue(PlaybackStateRules.shouldRestartAtEnd(position: 60, duration: 60))
        XCTAssertFalse(PlaybackStateRules.shouldRestartAtEnd(position: 20, duration: 60))
        XCTAssertFalse(PlaybackStateRules.shouldRestartAtEnd(position: 0, duration: 0))
        XCTAssertFalse(PlaybackStateRules.shouldRestartAtEnd(position: .nan, duration: 30))
        XCTAssertFalse(PlaybackStateRules.shouldRestartAtEnd(position: 30, duration: .infinity))
    }
    func testRestorationTargetSanitizesAndClampsOnlyKnownDuration() {
        XCTAssertEqual(PlaybackStateRules.restorationTarget(50, duration: 40), 40)
        XCTAssertEqual(PlaybackStateRules.restorationTarget(50, duration: 0), 50)
        XCTAssertEqual(PlaybackStateRules.restorationTarget(50, duration: nil), 50)
        XCTAssertEqual(PlaybackStateRules.restorationTarget(-5, duration: 60), 0)
        XCTAssertEqual(PlaybackStateRules.restorationTarget(.nan, duration: 60), 0)
        XCTAssertEqual(PlaybackStateRules.restorationTarget(50, duration: .nan), 50)
    }
}
