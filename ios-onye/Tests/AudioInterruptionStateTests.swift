import XCTest
@testable import Onye

final class AudioInterruptionStateTests: XCTestCase {
    func testDuplicateBeginDoesNotEraseOriginalResumeIntent() {
        var state = AudioInterruptionState()
        XCTAssertTrue(state.begin(wasPlaying: true))
        XCTAssertFalse(state.begin(wasPlaying: false))
        XCTAssertTrue(state.end(systemAllowsResume: true, sleepExpired: false))
        XCTAssertFalse(state.active)
        XCTAssertFalse(state.resumeCandidate)
        XCTAssertFalse(state.end(systemAllowsResume: true, sleepExpired: false))
    }

    func testExplicitPauseOrHeadphoneDisconnectPreventsResume() {
        var state = AudioInterruptionState()
        state.begin(wasPlaying: true)
        state.invalidateResume()
        XCTAssertFalse(state.end(systemAllowsResume: true, sleepExpired: false))
    }

    func testMustHaveBeenPlayingAndSystemMustAllowResume() {
        var state = AudioInterruptionState()
        state.begin(wasPlaying: false)
        XCTAssertFalse(state.end(systemAllowsResume: true, sleepExpired: false))
        state.begin(wasPlaying: true)
        XCTAssertFalse(state.end(systemAllowsResume: false, sleepExpired: false))
        state.begin(wasPlaying: true)
        XCTAssertFalse(state.end(systemAllowsResume: true, sleepExpired: true))
    }

    func testResetDiscardsPendingResume() {
        var state = AudioInterruptionState()
        state.begin(wasPlaying: true)
        state.reset()
        XCTAssertFalse(state.active)
        XCTAssertFalse(state.end(systemAllowsResume: true, sleepExpired: false))
    }
}
