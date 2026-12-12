import Foundation
import XCTest
@testable import Onye

final class ListeningRecapTests: XCTestCase {
    private func row(_ id: String, _ artist: String?, _ album: String?, _ albumArtist: String? = nil, _ count: Int = 1, _ last: Double? = nil) -> RecapTrack {
        RecapTrack(id: id, artist: artist, album: album, albumArtist: albumArtist, count: count, lastListen: last)
    }
    func testAggregateByArtistAndAlbumArtist() throws {
        let rows = [row("1", "A", "Shared", "Various", 5, 100), row("2", "B", "Shared", "Various", 3, 200),
                    row("3", "A", "Shared", nil, 2, 150), row("4", nil, nil, nil, 1)]
        let recap = try XCTUnwrap(ListeningRecapPolicy.make(rows: rows, missingCountEntries: 7))
        XCTAssertEqual(recap.plays, 11)
        XCTAssertEqual(recap.countedSongs, 4)
        XCTAssertEqual(recap.missingCountEntries, 7)
        XCTAssertEqual(recap.artists.first?.id, .known("A"))
        XCTAssertEqual(recap.artists.first?.plays, 7)
        XCTAssertEqual(recap.artists.first?.songs, 2)
        XCTAssertEqual(recap.artists.first?.lastListen, 150)
        XCTAssertEqual(recap.albums.first?.id, AlbumGroupKey(name: "Shared", artist: "Various"))
        XCTAssertEqual(recap.albums.first?.plays, 8)
        XCTAssertEqual(recap.albums.count, 3)
    }
    func testUnknownAndLiteralNamesRemainSeparate() throws {
        let rows = [row("1", nil, nil), row("2", "Nghệ sĩ không rõ", nil)]
        let recap = try XCTUnwrap(ListeningRecapPolicy.make(rows: rows, missingCountEntries: 0))
        XCTAssertEqual(recap.artists.count, 2)
        XCTAssertEqual(recap.albums.count, 2)
    }
    func testValidationAndTopLimit() throws {
        XCTAssertNil(ListeningRecapPolicy.make(rows: [row("1", nil, nil, nil, 0)], missingCountEntries: 0))
        XCTAssertNil(ListeningRecapPolicy.make(rows: [row("1", nil, nil), row("1", nil, nil)], missingCountEntries: 0))
        XCTAssertNil(ListeningRecapPolicy.make(rows: [], missingCountEntries: -1))
        let rows = (0..<25).map { row(String($0), "Artist \($0)", "Album \($0)") }
        let result = try XCTUnwrap(ListeningRecapPolicy.make(rows: rows, missingCountEntries: 0))
        XCTAssertEqual(result.plays, 25)
        XCTAssertEqual(result.artists.count, 20)
        XCTAssertEqual(result.albums.count, 20)
    }
}
