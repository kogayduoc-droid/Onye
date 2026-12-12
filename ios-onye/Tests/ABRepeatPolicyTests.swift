import XCTest
@testable import Onye

final class ABRepeatPolicyTests: XCTestCase {
    func testRangeValidation() {
        XCTAssertNotNil(ABRepeatRange.make(start: 10, end: 11, duration: 20))
        XCTAssertNil(ABRepeatRange.make(start: 10, end: 10.9, duration: 20))
        XCTAssertNil(ABRepeatRange.make(start: -1, end: 10, duration: 20))
        XCTAssertNil(ABRepeatRange.make(start: 1, end: 21, duration: 20))
        XCTAssertNil(ABRepeatRange.make(start: .nan, end: 10, duration: 20))
        XCTAssertNil(ABRepeatRange.make(start: 1, end: 10, duration: .infinity))
    }
    func testLoopOnlyWhenPlayingAndPastEnd() throws {
        let range = try XCTUnwrap(ABRepeatRange.make(start: 2, end: 5, duration: 10))
        XCTAssertFalse(range.shouldLoop(position: 4.99, playing: true))
        XCTAssertTrue(range.shouldLoop(position: 5, playing: true))
        XCTAssertFalse(range.shouldLoop(position: 6, playing: false))
        XCTAssertFalse(range.shouldLoop(position: .nan, playing: true))
    }
    func testDurationChangeOnlyInvalidatesWhenKnownAndTooShort() throws {
        let range = try XCTUnwrap(ABRepeatRange.make(start: 2, end: 8, duration: 10))
        XCTAssertTrue(range.isCompatible(with: 0))
        XCTAssertTrue(range.isCompatible(with: .nan))
        XCTAssertTrue(range.isCompatible(with: 8))
        XCTAssertFalse(range.isCompatible(with: 7.9))
    }
}
