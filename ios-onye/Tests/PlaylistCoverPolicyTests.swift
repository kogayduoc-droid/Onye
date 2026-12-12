import XCTest
@testable import Onye

final class PlaylistCoverPolicyTests: XCTestCase {
    func testOldPlaylistsDecodeAndStyleRoundTrips() throws {
        let json = #"{"id":"5DFB53E1-AD5B-4DB8-A29E-6AEE8C24DD56","name":"Old","trackIDs":["song"]}"#
        var playlist = try JSONDecoder().decode(LocalPlaylist.self, from: Data(json.utf8))
        XCTAssertNil(playlist.coverStyle)
        XCTAssertEqual(PlaylistCoverStyle.effective(playlist.coverStyle), .gradient)
        playlist.coverStyle = PlaylistCoverStyle.bloom.rawValue
        XCTAssertEqual(try JSONDecoder().decode(LocalPlaylist.self, from: JSONEncoder().encode(playlist)).coverStyle, "bloom")
        XCTAssertTrue(PlaylistCoverStyle.valid(nil))
        XCTAssertFalse(PlaylistCoverStyle.valid("not-a-style"))
    }
    func testCloneDoesNotBorrowPhotoFile() {
        XCTAssertNil(PlaylistCoverStyle.duplicate("photo"))
        XCTAssertEqual(PlaylistCoverStyle.duplicate("bloom"), "bloom")
    }
    func testTargetComparisonAndFileName() {
        let id = UUID()
        let before = LocalPlaylist(id: id, name: "A", trackIDs: ["a"])
        var now = before
        XCTAssertTrue(PlaylistCoverPolicy.sameTarget(now, before))
        now.trackIDs.append("b")
        XCTAssertFalse(PlaylistCoverPolicy.sameTarget(now, before))
        XCTAssertEqual(PlaylistCoverStyle.filename(id), id.uuidString.lowercased() + ".jpg")
        XCTAssertFalse(PlaylistCoverStyle.filename(id).contains("/"))
    }
    func testBackupRejectsUnknownStyle() {
        var p = LocalPlaylist(id: UUID(), name: "Mix", trackIDs: [])
        p.coverStyle = "unknown"
        let backup = LibraryBackup(version: 1, playlists: [p], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:])
        XCTAssertFalse(backup.isValid())
    }
}
