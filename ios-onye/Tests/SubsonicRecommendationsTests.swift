import Foundation
import XCTest
@testable import Onye

final class SubsonicRecommendationsTests: XCTestCase {
    func testParametersMatchArtistBasedEndpoints() throws {
        let similar = SubsonicRecommendations.similar(artistID: "id&1")
        XCTAssertEqual(similar.endpoint, "getSimilarSongs2")
        XCTAssertEqual(try XCTUnwrap(similar.parameters).first(where: { $0.name == "id" })?.value, "id&1")
        let top = SubsonicRecommendations.top(artistName: "Nhạc & bạn")
        XCTAssertEqual(top.endpoint, "getTopSongs")
        XCTAssertEqual(try XCTUnwrap(top.parameters).first(where: { $0.name == "artist" })?.value, "Nhạc & bạn")
        XCTAssertNil(SubsonicRecommendations.top(artistName: "  ").parameters)
        XCTAssertNil(SubsonicRecommendations.similar(artistID: String(repeating: "x", count: 2_001)).parameters)
    }
    func testDecodeArtistIDAndRecommendations() throws {
        let data = Data(#"{"song":[{"id":"song","title":"Title","artistId":"artist"}]}"#.utf8)
        let parsed = try JSONDecoder().decode(SubsonicRecommendedSongs.self, from: data)
        XCTAssertEqual(parsed.song?.first?.artistId, "artist")
        XCTAssertEqual(parsed.song?.first?.id, "song")
    }
}
