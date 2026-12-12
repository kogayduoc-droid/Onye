import Foundation
import XCTest
@testable import Onye

final class GenreRulesTests: XCTestCase {
    func testIdentityAndMissing() {
        XCTAssertEqual(GenreRules.key(" Rock "), .known("Rock"))
        XCTAssertEqual(GenreRules.key("  "), .unknown)
        XCTAssertNotEqual(GenreRules.key(nil), GenreRules.key("Thể loại không rõ"))
        XCTAssertTrue(GenreRules.less(.known("Rock"), .unknown))
        XCTAssertFalse(GenreRules.less(.unknown, .unknown))
    }
    func testSupportedTextTagIdentifiers() {
        XCTAssertTrue(GenreRules.isGenreTag("id3/TCON"))
        XCTAssertTrue(GenreRules.isGenreTag("itunes/©gen"))
        XCTAssertTrue(GenreRules.isGenreTag("vorbis/GENRE"))
        XCTAssertFalse(GenreRules.isGenreTag("itunes/gnre"))
    }
    func testOldOfflineMetadataWithoutGenreStillDecodes() throws {
        let data = Data(#"{"title":"Song","artist":"Artist","album":"Album","sourceKey":"key"}"#.utf8)
        let info = try JSONDecoder().decode(OfflineTrackInfo.self, from: data)
        XCTAssertEqual(info.title, "Song")
        XCTAssertNil(info.genre)
    }
}
