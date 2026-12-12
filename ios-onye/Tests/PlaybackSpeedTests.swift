import XCTest
@testable import Onye

final class PlaybackSpeedTests: XCTestCase {
    func testAllowedSpeeds() {
        XCTAssertTrue(PlaybackSpeed.valid(0.75))
        XCTAssertTrue(PlaybackSpeed.valid(1))
        XCTAssertTrue(PlaybackSpeed.valid(2))
        XCTAssertFalse(PlaybackSpeed.valid(0))
        XCTAssertFalse(PlaybackSpeed.valid(.nan))
        XCTAssertFalse(PlaybackSpeed.valid(.infinity))
    }
}
