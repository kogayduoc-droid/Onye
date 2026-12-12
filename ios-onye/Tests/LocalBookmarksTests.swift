import Foundation
import XCTest
@testable import Onye

final class LocalBookmarksTests: XCTestCase {
    func testBookmarkValidationAndReplacement() throws {
        let first = try XCTUnwrap(LocalBookmarks.setting(id: "song.mp3", seconds: 12.5, in: [:]))
        let changed = try XCTUnwrap(LocalBookmarks.setting(id: "song.mp3", seconds: 42, in: first))
        XCTAssertEqual(changed["song.mp3"], 42)
        XCTAssertNil(LocalBookmarks.setting(id: "", seconds: 1, in: [:]))
        XCTAssertNil(LocalBookmarks.setting(id: "a", seconds: .nan, in: [:]))
        XCTAssertNil(LocalBookmarks.setting(id: "a", seconds: -1, in: [:]))
        XCTAssertNil(LocalBookmarks.setting(id: "a", seconds: LocalBookmarks.maximumSeconds + 1, in: [:]))
    }
    func testOldBackupAndBookmarkRoundTrip() throws {
        let old = #"{"version":1,"playlists":[],"favorites":[],"recentIDs":[],"offlineInfo":{},"lyrics":{},"lyricOffsets":{}}"#
        XCTAssertNil(try JSONDecoder().decode(LibraryBackup.self, from: Data(old.utf8)).bookmarks)
        let backup = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:], bookmarks: ["a.mp3": 25])
        XCTAssertTrue(backup.isValid())
        XCTAssertEqual(try JSONDecoder().decode(LibraryBackup.self, from: JSONEncoder().encode(backup)).bookmarks?["a.mp3"], 25)
        let invalid = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:], bookmarks: ["a.mp3": -1])
        XCTAssertFalse(invalid.isValid())
    }
    func testApproximateSeekReporting() {
        XCTAssertFalse(LocalBookmarks.seekIsApproximate(requested: 100, actual: 102))
        XCTAssertTrue(LocalBookmarks.seekIsApproximate(requested: 100, actual: 102.1))
        XCTAssertTrue(LocalBookmarks.seekIsApproximate(requested: 100, actual: .nan))
        XCTAssertTrue(LocalBookmarks.seekIsApproximate(requested: -1, actual: 0))
    }
    func testCurrentTrackSeekNeedsKnownDurationAndInRange() {
        XCTAssertEqual(LocalBookmarks.currentTrackTarget(10, duration: 20), 10)
        XCTAssertNil(LocalBookmarks.currentTrackTarget(nil, duration: 20))
        XCTAssertNil(LocalBookmarks.currentTrackTarget(10, duration: 0))
        XCTAssertNil(LocalBookmarks.currentTrackTarget(21, duration: 20))
        XCTAssertNil(LocalBookmarks.currentTrackTarget(.nan, duration: 20))
        XCTAssertNil(LocalBookmarks.currentTrackTarget(10, duration: .infinity))
    }
    func testClearRequiresUnchangedValidSnapshot() {
        let expected = ["a.mp3": 20.0, "b.mp3": 1.0]
        XCTAssertEqual(LocalBookmarks.cleared(expected: expected, current: expected), [:])
        XCTAssertNil(LocalBookmarks.cleared(expected: expected, current: ["a.mp3": 21, "b.mp3": 1]))
        XCTAssertNil(LocalBookmarks.cleared(expected: expected, current: ["a.mp3": 20, "b.mp3": 1, "c.mp3": 2]))
        XCTAssertNil(LocalBookmarks.cleared(expected: ["a.mp3": .nan], current: ["a.mp3": .nan]))
    }
    func testOpenRequiresUnchangedValidBookmark() {
        XCTAssertTrue(LocalBookmarks.matchesOpenPosition(expected: 10, current: 10))
        XCTAssertFalse(LocalBookmarks.matchesOpenPosition(expected: 10, current: 11))
        XCTAssertFalse(LocalBookmarks.matchesOpenPosition(expected: 10, current: nil))
        XCTAssertFalse(LocalBookmarks.matchesOpenPosition(expected: .infinity, current: .infinity))
    }
}
