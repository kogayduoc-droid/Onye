import XCTest
@testable import Onye

final class SleepFadeRulesTests: XCTestCase {
    func testFadeClampsToValidRange() {
        XCTAssertEqual(SleepFadeRules.volume(enabled: true, remaining: 20), 1)
        XCTAssertEqual(SleepFadeRules.volume(enabled: true, remaining: 5), 0.5)
        XCTAssertEqual(SleepFadeRules.volume(enabled: true, remaining: -1), 0)
    }
    func testDisabledOrUnknownDoesNotReduceVolume() {
        XCTAssertEqual(SleepFadeRules.volume(enabled: false, remaining: 2), 1)
        XCTAssertEqual(SleepFadeRules.volume(enabled: true, remaining: nil), 1)
        XCTAssertEqual(SleepFadeRules.volume(enabled: true, remaining: .nan), 1)
    }
    func testSectionLoopDoesNotFadeForEndOfTrackButTimedSleepStillFades() {
        XCTAssertNil(SleepFadeRules.remaining(timerRemaining: nil, sleepAfterTrack: true, duration: 100, position: 99, loopingSection: true))
        XCTAssertEqual(SleepFadeRules.remaining(timerRemaining: nil, sleepAfterTrack: true, duration: 100, position: 99, loopingSection: false), 1)
        XCTAssertEqual(SleepFadeRules.remaining(timerRemaining: 4, sleepAfterTrack: true, duration: 100, position: 99, loopingSection: true), 4)
        XCTAssertNil(SleepFadeRules.remaining(timerRemaining: nil, sleepAfterTrack: true, duration: .infinity, position: 1, loopingSection: false))
    }
}
