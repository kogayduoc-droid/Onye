import XCTest
@testable import Onye

final class PlaybackJumpPolicyTests: XCTestCase {
    func testDefaultAndSupportedIntervals() {
        XCTAssertEqual(PlaybackJumpPolicy.interval(0), 15)
        XCTAssertEqual(PlaybackJumpPolicy.interval(30), 30)
        XCTAssertEqual(PlaybackJumpPolicy.interval(Int.max), 15)
    }
    func testJumpClampsAndRejectsInvalid() {
        XCTAssertEqual(PlaybackJumpPolicy.target(position: 20, duration: 60, seconds: -15), 5)
        XCTAssertEqual(PlaybackJumpPolicy.target(position: 10, duration: 60, seconds: -15), 0)
        XCTAssertEqual(PlaybackJumpPolicy.target(position: 50, duration: 60, seconds: 15), 60)
        XCTAssertNil(PlaybackJumpPolicy.target(position: 5, duration: 0, seconds: 5))
        XCTAssertNil(PlaybackJumpPolicy.target(position: .nan, duration: 60, seconds: 5))
        XCTAssertNil(PlaybackJumpPolicy.target(position: 1, duration: .infinity, seconds: 5))
        XCTAssertNil(PlaybackJumpPolicy.target(position: 1, duration: 60, seconds: .infinity))
    }
}
