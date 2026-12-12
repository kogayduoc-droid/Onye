import XCTest
@testable import Onye

final class LibraryBackupTests: XCTestCase {
    private func backup(offset: Double = 0, version: Int = 1) -> LibraryBackup {
        LibraryBackup(version: version, playlists: [], favorites: ["song.mp3"], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: ["onye.lrc.offset.test": offset])
    }
    func testValidBackup() { XCTAssertTrue(backup().isValid()) }
    func testUnsupportedVersionAndOffsetRejected() {
        XCTAssertFalse(backup(version: 2).isValid())
        XCTAssertFalse(backup(offset: 31).isValid())
        XCTAssertFalse(backup(offset: .nan).isValid())
    }
    func testDuplicateRecentAndPlaylistTracksRejected() {
        let duplicate = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: ["a", "a"], offlineInfo: [:], lyrics: [:], lyricOffsets: [:])
        XCTAssertFalse(duplicate.isValid())
        let playlist = LocalPlaylist(id: UUID(), name: "Mix", trackIDs: ["a", "a"])
        let duplicatePlaylist = LibraryBackup(version: 1, playlists: [playlist], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:])
        XCTAssertFalse(duplicatePlaylist.isValid())
    }
    func testUnrelatedKeyRejected() {
        let value = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: ["password": "secret"], lyricOffsets: [:])
        XCTAssertFalse(value.isValid())
    }
}
