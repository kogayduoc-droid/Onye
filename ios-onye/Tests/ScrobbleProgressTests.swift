import XCTest
@testable import Onye

final class ScrobbleProgressTests: XCTestCase {
    func testNowPlayingAndSingleSubmissionAfterHalf() {
        var state = ScrobbleProgress()
        XCTAssertTrue(state.tick(now: 0, playing: true, duration: 30).nowPlaying)
        var sent = 0
        for second in 1...20 {
            let event = state.tick(now: Double(second), playing: true, duration: 30)
            if event.submit { sent += 1 }
            XCTAssertFalse(event.nowPlaying)
        }
        XCTAssertEqual(sent, 1)
    }
    func testPausesAndLongGapsDoNotOvercount() {
        var state = ScrobbleProgress()
        _ = state.tick(now: 0, playing: true, duration: 60)
        _ = state.tick(now: 100, playing: true, duration: 60)
        XCTAssertEqual(state.listened, 2, accuracy: 0.001)
        state.interrupt()
        _ = state.tick(now: 200, playing: true, duration: 60)
        XCTAssertEqual(state.listened, 2, accuracy: 0.001)
        _ = state.tick(now: 201, playing: false, duration: 60)
        _ = state.tick(now: 210, playing: true, duration: 60)
        XCTAssertEqual(state.listened, 2, accuracy: 0.001)
    }
    func testShortUnknownAndInvalidDurationsDoNotSubmit() {
        var state = ScrobbleProgress()
        _ = state.tick(now: 0, playing: true, duration: 29)
        for second in 1...300 {
            XCTAssertFalse(state.tick(now: Double(second), playing: true, duration: 29).submit)
        }
        XCTAssertFalse(state.tick(now: 301, playing: true, duration: .nan).submit)
        XCTAssertTrue(state.tick(now: 302, playing: true, duration: 600).submit)
    }
    func testRetryInterruptPreservesSubmittedStateAndSkipsGap() {
        var progress = ScrobbleProgress()
        _ = progress.tick(now: 0, playing: true, duration: 30)
        for second in 1...15 { _ = progress.tick(now: Double(second), playing: true, duration: 30) }
        XCTAssertTrue(progress.sentSubmission)
        let previous = progress.listened
        progress.interrupt()
        let event = progress.tick(now: 100, playing: true, duration: 30)
        XCTAssertFalse(event.nowPlaying)
        XCTAssertFalse(event.submit)
        XCTAssertEqual(progress.listened, previous)
    }
}
