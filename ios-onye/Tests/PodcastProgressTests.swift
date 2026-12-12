import Foundation
import XCTest
@testable import Onye

final class PodcastProgressTests: XCTestCase {
    func testHashedIdentityAndValidPositions() throws {
        let server = try XCTUnwrap(URL(string: "https://example.org"))
        let id = PodcastProgress.identifier(server: server, user: "alice", channel: "channel", episode: "episode")
        XCTAssertTrue(PodcastProgress.validID(id))
        XCTAssertFalse(id.contains("alice"))
        XCTAssertFalse(id.contains("example"))
        XCTAssertNotEqual(id, PodcastProgress.identifier(server: server, user: "bob", channel: "channel", episode: "episode"))
        XCTAssertNotEqual(id, PodcastProgress.identifier(server: server, user: "alice", channel: "channel", episode: "other"))
        XCTAssertNil(PodcastProgress.setting(id: id, position: 0, in: [:]))
        XCTAssertNil(PodcastProgress.setting(id: id, position: .infinity, in: [:]))
        let values = try XCTUnwrap(PodcastProgress.setting(id: id, position: 42, in: [:]))
        XCTAssertTrue(PodcastProgress.valid(values))
        XCTAssertFalse(PodcastProgress.valid(["https://example.com/?token=x": 42]))
    }
    func testBackupRoundTripAndLegacy() throws {
        let id = PodcastProgress.prefix + String(repeating: "a", count: 64)
        let backup = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:], podcastProgress: [id: 60])
        XCTAssertTrue(backup.isValid())
        let decoded = try JSONDecoder().decode(LibraryBackup.self, from: JSONEncoder().encode(backup))
        XCTAssertEqual(decoded.podcastProgress?[id], 60)
        var invalid = backup
        invalid.podcastProgress = [id: -1]
        XCTAssertFalse(invalid.isValid())
        let legacy = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:])
        XCTAssertNil(try JSONDecoder().decode(LibraryBackup.self, from: JSONEncoder().encode(legacy)).podcastProgress)
    }
}
