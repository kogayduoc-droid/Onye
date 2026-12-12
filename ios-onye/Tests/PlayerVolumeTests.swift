import XCTest
@testable import Onye

final class PlayerVolumeTests: XCTestCase {
    func testDefaultAndClamping() {
        XCTAssertEqual(PlayerVolumePolicy.percentage(nil), 100)
        XCTAssertEqual(PlayerVolumePolicy.percentage(-1), 0)
        XCTAssertEqual(PlayerVolumePolicy.percentage(101), 100)
        XCTAssertEqual(PlayerVolumePolicy.percentage(42), 42)
    }
    func testCombinedGainFadeAndMute() {
        XCTAssertEqual(PlayerVolumePolicy.combined(userPercent: 50, replayGain: 0.5, fade: 0.5), 0.125, accuracy: 0.0001)
        XCTAssertEqual(PlayerVolumePolicy.combined(userPercent: 0, replayGain: 1, fade: 1), 0)
        XCTAssertEqual(PlayerVolumePolicy.combined(userPercent: 100, replayGain: 5, fade: 5), 1)
        XCTAssertEqual(PlayerVolumePolicy.combined(userPercent: 100, replayGain: .nan, fade: 0), 0)
        XCTAssertEqual(PlayerVolumePolicy.combined(userPercent: 100, replayGain: -1, fade: 1), 0)
    }
}
