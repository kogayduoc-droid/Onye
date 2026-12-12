import Foundation
import XCTest
@testable import Onye

final class SubsonicGenreTests: XCTestCase {
    func testGenreDecodeAndParameters() throws {
        let genre = try JSONDecoder().decode(SubsonicGenre.self, from: Data(#"{"value":"Nhạc & Jazz","songCount":5,"albumCount":2}"#.utf8))
        XCTAssertEqual(genre.id, "Nhạc & Jazz")
        XCTAssertEqual(genre.songCount, 5)
        let parameters = try XCTUnwrap(SubsonicGenrePolicy.parameters(genre: genre.value, offset: 50))
        XCTAssertEqual(parameters.first(where: { $0.name == "genre" })?.value, genre.value)
        XCTAssertEqual(parameters.first(where: { $0.name == "count" })?.value, "50")
        XCTAssertEqual(parameters.first(where: { $0.name == "offset" })?.value, "50")
    }
    func testInvalidGenres() {
        XCTAssertNil(SubsonicGenrePolicy.parameters(genre: "  ", offset: 0))
        XCTAssertNil(SubsonicGenrePolicy.parameters(genre: String(repeating: "x", count: 2_001), offset: 0))
    }
}
