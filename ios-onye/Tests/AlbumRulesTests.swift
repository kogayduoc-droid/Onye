import XCTest
@testable import Onye

final class AlbumRulesTests: XCTestCase {
    func testParsesCommonNumberFormats() {
        XCTAssertEqual(AlbumRules.number(from: "3/12"), 3)
        XCTAssertEqual(AlbumRules.number(from: "  4  "), 4)
        XCTAssertNil(AlbumRules.number(from: "0"))
        XCTAssertNil(AlbumRules.number(from: "abc"))
    }
    func testSortsDiscAndTrackBeforeUnknown() {
        let a = AlbumSortKey(disc: 1, track: 2, title: "B")
        let b = AlbumSortKey(disc: 2, track: 1, title: "A")
        let missing = AlbumSortKey(disc: 1, track: nil, title: "C")
        XCTAssertTrue(AlbumRules.less(a, b))
        XCTAssertTrue(AlbumRules.less(a, missing))
        XCTAssertFalse(AlbumRules.less(b, a))
    }
    func testAlbumIdentityDoesNotMergeMissingTagsWithRealNames() {
        let missing = AlbumGrouping.key(album: nil, albumArtist: nil, artist: nil)
        let named = AlbumGrouping.key(album: "Album không rõ", albumArtist: nil, artist: "Nghệ sĩ không rõ")
        XCTAssertNotEqual(missing, named)
        XCTAssertEqual(missing.displayName, named.displayName)
        XCTAssertTrue(AlbumGrouping.less(named, missing))
        XCTAssertFalse(AlbumGrouping.less(missing, named))
    }
    func testAlbumArtistPreferredWithFallback() {
        let key = AlbumGrouping.key(album: " Mix ", albumArtist: " Group ", artist: "Solo")
        XCTAssertEqual(key.name, "Mix")
        XCTAssertEqual(key.artist, "Group")
        XCTAssertEqual(AlbumGrouping.key(album: "Mix", albumArtist: " ", artist: "Solo").artist, "Solo")
        XCTAssertFalse(AlbumGrouping.less(key, key))
    }
}
