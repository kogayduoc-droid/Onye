import XCTest
@testable import Onye

final class SubsonicRecentSearchTests: XCTestCase {
    func testRecordsKindsIndependentlyAndMovesExistingToFront() throws {
        let song = try XCTUnwrap(SubsonicRecentSearch.item(kind: .song, id: "same", title: "Song", byline: "Artist"))
        let album = try XCTUnwrap(SubsonicRecentSearch.item(kind: .album, id: "same", title: "Album", byline: nil))
        let first = try XCTUnwrap(SubsonicRecentSearch.record(song, existing: []))
        let second = try XCTUnwrap(SubsonicRecentSearch.record(album, existing: first))
        XCTAssertEqual(second, [album, song])
        XCTAssertEqual(SubsonicRecentSearch.record(song, existing: second), [song, album])
    }
    func testRejectsInvalidIDsAndStripsControlsFromText() throws {
        XCTAssertNil(SubsonicRecentSearch.item(kind: .song, id: "", title: "a", byline: nil))
        XCTAssertNil(SubsonicRecentSearch.item(kind: .song, id: "a\nb", title: "a", byline: nil))
        XCTAssertNil(SubsonicRecentSearch.item(kind: .song, id: String(repeating: "x", count: 2_001), title: "a", byline: nil))
        XCTAssertNil(SubsonicRecentSearch.item(kind: .artist, id: "a", title: " \n", byline: nil))
        let item = try XCTUnwrap(SubsonicRecentSearch.item(kind: .artist, id: "a", title: "  hello\nworld  ", byline: "  "))
        XCTAssertEqual(item.title, "helloworld")
        XCTAssertNil(item.byline)
        XCTAssertTrue(SubsonicRecentSearch.valid([item]))
    }
    func testCapAndClearRequireSnapshot() throws {
        let entries = try (0..<30).map { index in
            try XCTUnwrap(SubsonicRecentSearch.item(kind: .song, id: "\(index)", title: "Song", byline: nil))
        }
        let new = try XCTUnwrap(SubsonicRecentSearch.item(kind: .artist, id: "new", title: "Artist", byline: nil))
        let updated = try XCTUnwrap(SubsonicRecentSearch.record(new, existing: entries))
        XCTAssertEqual(updated.count, 30)
        XCTAssertEqual(updated.first, new)
        XCTAssertFalse(updated.contains(entries[29]))
        XCTAssertEqual(SubsonicRecentSearch.clearing(expected: updated, current: updated), [])
        XCTAssertNil(SubsonicRecentSearch.clearing(expected: entries, current: updated))
    }
    func testRejectsUnnormalizedAndDuplicateItems() throws {
        let valid = try XCTUnwrap(SubsonicRecentSearch.item(kind: .song, id: "a", title: "A", byline: nil))
        let forged = SubsonicRecentItem(id: valid.id, title: " A ", byline: nil)
        XCTAssertFalse(SubsonicRecentSearch.valid([forged]))
        XCTAssertFalse(SubsonicRecentSearch.valid([valid, valid]))
        XCTAssertNil(SubsonicRecentSearch.record(forged, existing: []))
    }
    func testPlaylistCanShareAnIDWithOtherKinds() throws {
        let song = try XCTUnwrap(SubsonicRecentSearch.item(kind: .song, id: "123", title: "Song", byline: nil))
        let playlist = try XCTUnwrap(SubsonicRecentSearch.item(kind: .playlist, id: "123", title: "Mix", byline: "Owner"))
        XCTAssertNotEqual(song.id, playlist.id)
        XCTAssertEqual(playlist.kindLabel, "Playlist")
        XCTAssertTrue(SubsonicRecentSearch.valid([song, playlist]))
    }
    func testPlaylistLookupRejectsStaleAmbiguousOrMismatchedResponse() {
        XCTAssertEqual(SubsonicRecentSearch.playlistIndex(requested: "p", playlistIDs: ["a", "p"], returned: "p", entryCount: 10), 1)
        XCTAssertEqual(SubsonicRecentSearch.playlistIndex(requested: "p", playlistIDs: ["p"], returned: nil, entryCount: 0), 0)
        XCTAssertNil(SubsonicRecentSearch.playlistIndex(requested: "p", playlistIDs: ["a"], returned: "p", entryCount: 0))
        XCTAssertNil(SubsonicRecentSearch.playlistIndex(requested: "p", playlistIDs: ["p", "p"], returned: "p", entryCount: 0))
        XCTAssertNil(SubsonicRecentSearch.playlistIndex(requested: "p", playlistIDs: ["p"], returned: "q", entryCount: 0))
        XCTAssertNil(SubsonicRecentSearch.playlistIndex(requested: "p", playlistIDs: ["p"], returned: "p", entryCount: 10_001))
        XCTAssertNil(SubsonicRecentSearch.playlistIndex(requested: "p", playlistIDs: ["p"], returned: "p", entryCount: -1))
    }
    func testReturnedIDChecksAreOptionalButRejectMismatches() {
        XCTAssertTrue(SubsonicRecentSearch.matchesResponseID(requested: "id", returned: nil))
        XCTAssertTrue(SubsonicRecentSearch.matchesResponseID(requested: "id", returned: "id"))
        XCTAssertFalse(SubsonicRecentSearch.matchesResponseID(requested: "id", returned: "other"))
        XCTAssertFalse(SubsonicRecentSearch.matchesResponseID(requested: "", returned: nil))
    }

}
