import XCTest
@testable import Onye

final class ArtistRulesTests: XCTestCase {
    func testMissingAndRealUnknownLabelStayDistinct() {
        XCTAssertEqual(ArtistRules.key(nil), .unknown)
        XCTAssertEqual(ArtistRules.key(" \n"), .unknown)
        XCTAssertEqual(ArtistRules.key(" Nghệ sĩ không rõ "), .known("Nghệ sĩ không rõ"))
        XCTAssertNotEqual(ArtistRules.key(nil), ArtistRules.key("Nghệ sĩ không rõ"))
    }
    func testNamesAreTrimmedButNotSplitOrMerged() {
        XCTAssertEqual(ArtistRules.key("  A & B "), .known("A & B"))
        XCTAssertNotEqual(ArtistRules.key("Artist"), ArtistRules.key("artist"))
    }
    func testUnknownIsLastAndComparisonIsIrreflexive() {
        XCTAssertTrue(ArtistRules.less(.known("A"), .unknown))
        XCTAssertFalse(ArtistRules.less(.unknown, .known("A")))
        XCTAssertFalse(ArtistRules.less(.unknown, .unknown))
        XCTAssertFalse(ArtistRules.less(.known("A"), .known("A")))
    }
}
