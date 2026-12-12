import Foundation
import XCTest
@testable import Onye

final class SubsonicSearchParametersTests: XCTestCase {
    func testEachPageRequestsOnlyItsOwnCategory() {
        func values(_ page: SubsonicSearchParameters.Page) -> [String: String] {
            Dictionary(uniqueKeysWithValues: SubsonicSearchParameters.make(query: "Bài & ca", page: page).map { ($0.name, $0.value ?? "") })
        }
        let initial = values(.initial)
        XCTAssertEqual(initial["query"], "Bài & ca")
        XCTAssertEqual(initial["songCount"], "50")
        XCTAssertEqual(initial["artistCount"], "20")
        XCTAssertEqual(initial["albumCount"], "20")
        let artists = values(.artists(20))
        XCTAssertEqual(artists["artistCount"], "20")
        XCTAssertEqual(artists["artistOffset"], "20")
        XCTAssertEqual(artists["songCount"], "0")
        XCTAssertEqual(artists["albumCount"], "0")
        let albums = values(.albums(40))
        XCTAssertEqual(albums["albumOffset"], "40")
        XCTAssertEqual(albums["artistCount"], "0")
        XCTAssertEqual(values(.songs(-1))["songOffset"], "0")
    }
    func testDecodeCombinedAndPartialSearchResults() throws {
        let text = #"{"song":[{"id":"s","title":"Song"}],"artist":[{"id":"r","name":"Artist","albumCount":2}],"album":[{"id":"a","name":"Album","artist":"Artist"}]}"#
        let result = try JSONDecoder().decode(SubsonicSearchResult.self, from: Data(text.utf8))
        XCTAssertEqual(result.song?.first?.id, "s")
        XCTAssertEqual(result.artist?.first?.name, "Artist")
        XCTAssertEqual(result.album?.first?.name, "Album")
        let partial = try JSONDecoder().decode(SubsonicSearchResult.self, from: Data(#"{"song":[]}"#.utf8))
        XCTAssertNil(partial.album)
        XCTAssertNil(partial.artist)
    }
}
