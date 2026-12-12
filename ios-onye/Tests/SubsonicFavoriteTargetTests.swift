import Foundation
import XCTest
@testable import Onye

final class SubsonicFavoriteTargetTests: XCTestCase {
    func testParameterUsesID3SpecificKeys() throws {
        let album = try XCTUnwrap(SubsonicFavoriteTarget.album("a&1").parameter)
        XCTAssertEqual(album.name, "albumId")
        XCTAssertEqual(album.value, "a&1")
        let artist = try XCTUnwrap(SubsonicFavoriteTarget.artist("r1").parameter)
        XCTAssertEqual(artist.name, "artistId")
        XCTAssertNil(SubsonicFavoriteTarget.artist("").parameter)
        XCTAssertNil(SubsonicFavoriteTarget.album(String(repeating: "x", count: 2_001)).parameter)
    }
    func testDecodeAllStarredCategoriesAndPartial() throws {
        let json = #"{"song":[{"id":"s","title":"Song"}],"album":[{"id":"a","name":"Album","starred":"2026"}],"artist":[{"id":"r","name":"Artist","starred":"2026"}]}"#
        let parsed = try JSONDecoder().decode(SubsonicStarred.self, from: Data(json.utf8))
        XCTAssertEqual(parsed.song?.first?.id, "s")
        XCTAssertEqual(parsed.album?.first?.starred, "2026")
        XCTAssertEqual(parsed.artist?.first?.starred, "2026")
        let partial = try JSONDecoder().decode(SubsonicStarred.self, from: Data(#"{"song":[]}"#.utf8))
        XCTAssertNil(partial.album)
        XCTAssertNil(partial.artist)
    }
}
