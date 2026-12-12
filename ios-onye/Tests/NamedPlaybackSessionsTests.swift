import XCTest
@testable import Onye

final class NamedPlaybackSessionsTests: XCTestCase {
    func testCaptureLocalOnlyAndCounts() throws {
        let queue = [QueuePlaylistItem(id: "a", isLocal: true), QueuePlaylistItem(id: "remote", isLocal: false),
                     QueuePlaylistItem(id: "a", isLocal: true), QueuePlaylistItem(id: "missing", isLocal: true)]
        let result = try XCTUnwrap(NamedPlaybackSessions.capture(current: "a", queue: queue, available: ["a"], position: 5, shuffle: true, repeatMode: 1))
        XCTAssertEqual(result.snapshot.queueIDs, ["a"])
        XCTAssertEqual(result.skippedRemote, 1)
        XCTAssertEqual(result.skippedDuplicates, 1)
        XCTAssertEqual(result.skippedUnavailable, 1)
        XCTAssertNil(NamedPlaybackSessions.capture(current: "missing", queue: queue, available: ["a"], position: 1, shuffle: false, repeatMode: 0))
    }
    func testStrictLimitAndStructure() throws {
        let entries = (0..<5_001).map { QueuePlaylistItem(id: "a\($0)", isLocal: true) }
        XCTAssertNil(NamedPlaybackSessions.capture(current: "a0", queue: entries, available: Set(entries.map(\.id)), position: 2, shuffle: false, repeatMode: 0))
        let a = PlaybackSnapshot(currentID: "a", queueIDs: ["a"], position: 1, shuffle: false, repeatMode: 0)
        var b = a; b.position = 9
        XCTAssertTrue(NamedPlaybackSessions.sameStructure(a, b))
        b.shuffle = true
        XCTAssertFalse(NamedPlaybackSessions.sameStructure(a, b))
    }
    func testBackupRoundtripAndMalformedData() throws {
        let snapshot = PlaybackSnapshot(currentID: "a", queueIDs: ["a"], position: 2, shuffle: false, repeatMode: 0)
        let session = NamedPlaybackSession(id: UUID(), name: "Mix", savedAt: 1, snapshot: snapshot)
        XCTAssertTrue(NamedPlaybackSessions.valid([session]))
        XCTAssertFalse(NamedPlaybackSessions.valid([session, session]))
        var backup = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:], namedSessions: [session])
        XCTAssertTrue(backup.isValid())
        XCTAssertEqual(try JSONDecoder().decode(LibraryBackup.self, from: JSONEncoder().encode(backup)).namedSessions, [session])
        backup.namedSessions = [session, session]
        XCTAssertFalse(backup.isValid())
        let old = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:])
        XCTAssertNil(try JSONDecoder().decode(LibraryBackup.self, from: JSONEncoder().encode(old)).namedSessions)
    }
}
