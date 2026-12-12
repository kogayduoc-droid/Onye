import Foundation
import XCTest
@testable import Onye

final class SubsonicCollectionInfoTests: XCTestCase {
    func testDecodeAndRestrictMetadata() throws {
        let data = Data(#"{"biography":"<b>Hello</b>","musicBrainzId":"6e1d48f7-717c-416e-af35-5d2454a13af2","largeImageUrl":"https://untrusted.invalid"}"#.utf8)
        let info = try JSONDecoder().decode(SubsonicArtistInfo.self, from: data)
        XCTAssertEqual(SubsonicCollectionInfoPolicy.cleanText(info.biography), "<b>Hello</b>")
        XCTAssertEqual(SubsonicCollectionInfoPolicy.musicBrainzID(info.musicBrainzId), "6e1d48f7-717c-416e-af35-5d2454a13af2")
        XCTAssertNil(SubsonicCollectionInfoPolicy.musicBrainzID("https://example.com/?token=x"))
        XCTAssertNil(SubsonicCollectionInfoPolicy.cleanText("   \n"))
        XCTAssertEqual(SubsonicCollectionInfoPolicy.cleanText(String(repeating: "x", count: 20_001))?.count, 20_000)
    }
    func testAlbumInfoCanOmitFields() throws {
        let album = try JSONDecoder().decode(SubsonicAlbumInfo.self, from: Data("{}".utf8))
        XCTAssertNil(album.notes)
        XCTAssertNil(album.musicBrainzId)
    }
}
