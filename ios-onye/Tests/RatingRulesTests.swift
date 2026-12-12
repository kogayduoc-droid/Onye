import Foundation
import XCTest
@testable import Onye

final class RatingRulesTests: XCTestCase {
    func testValidRangeAndUnrated() {
        XCTAssertTrue(RatingRules.validRequest(0))
        XCTAssertTrue(RatingRules.validRequest(5))
        XCTAssertFalse(RatingRules.validRequest(-1))
        XCTAssertFalse(RatingRules.validRequest(6))
        XCTAssertNil(RatingRules.displayed(0))
        XCTAssertEqual(RatingRules.displayed(3), 3)
    }
    func testDecodeRatingAsNumberStringAndMissing() throws {
        func song(_ raw: String) throws -> SubsonicSong { try JSONDecoder().decode(SubsonicSong.self, from: Data(raw.utf8)) }
        XCTAssertEqual(try song(#"{"id":"1","title":"Song","userRating":4}"#).userRating, 4)
        XCTAssertEqual(try song(#"{"id":"1","title":"Song","userRating":"3"}"#).userRating, 3)
        XCTAssertNil(try song(#"{"id":"1","title":"Song","userRating":"bad"}"#).userRating)
        XCTAssertNil(try song(#"{"id":"1","title":"Song"}"#).userRating)
        XCTAssertNil(try song(#"{"id":"1","title":"Song","userRating":6}"#).userRating)
    }
}
