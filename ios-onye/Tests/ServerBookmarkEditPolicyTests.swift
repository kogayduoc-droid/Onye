import XCTest
@testable import Onye

final class ServerBookmarkEditPolicyTests: XCTestCase {
    func testStrictSecondsAndFractionParsing() {
        XCTAssertEqual(ServerBookmarkEditPolicy.milliseconds(from: " 12.345 "), 12_345)
        XCTAssertEqual(ServerBookmarkEditPolicy.milliseconds(from: "1,2"), 1_200)
        XCTAssertEqual(ServerBookmarkEditPolicy.milliseconds(from: "0.01"), 10)
        XCTAssertEqual(ServerBookmarkEditPolicy.milliseconds(from: "604800"), 604_800_000)
        for invalid in ["", "-1", "1e2", "1.", ".1", "1.0000", "604800.001", "１２", "1,2.3", "999999999999999"] {
            XCTAssertNil(ServerBookmarkEditPolicy.milliseconds(from: invalid), invalid)
        }
        XCTAssertEqual(ServerBookmarkEditPolicy.displaySeconds(12_345), "12.345")
    }
    func testCommentBoundaries() {
        XCTAssertTrue(ServerBookmarkEditPolicy.validComment(""))
        XCTAssertTrue(ServerBookmarkEditPolicy.validComment(String(repeating: "a", count: 300)))
        XCTAssertFalse(ServerBookmarkEditPolicy.validComment(String(repeating: "a", count: 301)))
        XCTAssertFalse(ServerBookmarkEditPolicy.validComment("line\nbreak"))
        XCTAssertFalse(ServerBookmarkEditPolicy.validComment(String(repeating: "🎵", count: 251)))
    }
}
