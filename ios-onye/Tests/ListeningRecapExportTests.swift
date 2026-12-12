import Foundation
import XCTest
@testable import Onye

final class ListeningRecapExportTests: XCTestCase {
    func testGroupSelectionUsesSameKeysAsRecap() {
        let artist = RecapSelection.artist(.unknown)
        XCTAssertTrue(artist.matches(artist: nil, album: "A", albumArtist: nil))
        XCTAssertFalse(artist.matches(artist: "Nghệ sĩ không rõ", album: "A", albumArtist: nil))
        let key = AlbumGrouping.key(album: "Album", albumArtist: "Various", artist: "Singer")
        let album = RecapSelection.album(key)
        XCTAssertTrue(album.matches(artist: "Another", album: "Album", albumArtist: "Various"))
        XCTAssertFalse(album.matches(artist: "Singer", album: "Album", albumArtist: nil))
    }
    func testCSVHasBOMAndNeutralizesSpreadsheetFormulas() throws {
        let rows = [RecapTrack(id: "1", artist: "=danger", album: "+evil", albumArtist: nil, count: 3, lastListen: 100)]
        let recap = try XCTUnwrap(ListeningRecapPolicy.make(rows: rows, missingCountEntries: 2, now: Date(timeIntervalSince1970: 0)))
        let data = try XCTUnwrap(ListeningRecapExport.encode(recap))
        XCTAssertEqual(Array(data.prefix(3)), [0xef, 0xbb, 0xbf])
        let text = try XCTUnwrap(String(data: data.dropFirst(3), encoding: .utf8))
        XCTAssertTrue(text.contains("\"'=danger\""))
        XCTAssertTrue(text.contains("\"'+evil\""))
        XCTAssertTrue(text.contains("1970-01-01T00:00:00Z"))
        XCTAssertTrue(text.contains("\"nghe_si\""))
        XCTAssertTrue(text.contains("\"album\""))
    }
}
