import Foundation
import XCTest
@testable import Onye

final class SubsonicAlbumOrderTests: XCTestCase {
    func testExpectedAPIValuesAndPageParameters() {
        XCTAssertEqual(Set(SubsonicAlbumOrder.allCases.map(\.rawValue)), Set(["newest", "highest", "frequent", "recent", "starred", "alphabeticalByName", "alphabeticalByArtist"]))
        let parameters = SubsonicAlbumOrder.alphabeticalByArtist.parameters(offset: 50)
        XCTAssertEqual(parameters.first(where: { $0.name == "type" })?.value, "alphabeticalByArtist")
        XCTAssertEqual(parameters.first(where: { $0.name == "size" })?.value, "50")
        XCTAssertEqual(parameters.first(where: { $0.name == "offset" })?.value, "50")
        XCTAssertEqual(SubsonicAlbumOrder.newest.parameters(offset: -5).last?.value, "0")
    }
    func testYearAndGenreFiltersPreserveParametersAcrossPages() throws {
        let years = SubsonicAlbumFilter.years(2025, 2000)
        let items = try XCTUnwrap(years.parameters(offset: 50))
        XCTAssertEqual(items.first(where: { $0.name == "type" })?.value, "byYear")
        XCTAssertEqual(items.first(where: { $0.name == "fromYear" })?.value, "2025")
        XCTAssertEqual(items.first(where: { $0.name == "toYear" })?.value, "2000")
        XCTAssertEqual(items.first(where: { $0.name == "offset" })?.value, "50")
        XCTAssertNil(SubsonicAlbumFilter.years(0, 2000).parameters(offset: 0))
        let genre = try XCTUnwrap(SubsonicAlbumFilter.genre("Nhạc & Jazz").parameters(offset: 100))
        XCTAssertEqual(genre.first(where: { $0.name == "genre" })?.value, "Nhạc & Jazz")
        XCTAssertEqual(genre.first(where: { $0.name == "offset" })?.value, "100")
        XCTAssertNil(SubsonicAlbumFilter.genre(" ").parameters(offset: 0))
    }
}
