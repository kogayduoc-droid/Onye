import Foundation
import XCTest
@testable import Onye

final class BackupRestorePolicyTests: XCTestCase {
    func testAbsentFieldsRetainCurrentValues() {
        let current = ["track.mp3": 7]
        let missing: [String: Int]? = nil
        XCTAssertEqual(BackupRestorePolicy.replacement(missing, keeping: current), current)
    }
    func testPresentEmptyAndNonemptyReplace() {
        let current = ["track.mp3": 7]
        XCTAssertEqual(BackupRestorePolicy.replacement([String: Int](), keeping: current), [:])
        XCTAssertEqual(BackupRestorePolicy.replacement(["other.mp3": 3], keeping: current), ["other.mp3": 3])
    }
    func testLegacyJSONKeepsMissingOptionalFields() throws {
        let json = """
        {"version":1,"playlists":[],"favorites":[],"recentIDs":[],"offlineInfo":{},"lyrics":{},"lyricOffsets":{}}
        """
        let backup = try JSONDecoder().decode(LibraryBackup.self, from: Data(json.utf8))
        XCTAssertTrue(backup.isValid())
        XCTAssertNil(backup.playCounts)
        XCTAssertNil(backup.trackOverrides)
        XCTAssertNil(backup.lastListens)
        XCTAssertNil(backup.bookmarks)
        XCTAssertEqual(BackupRestorePolicy.replacement(backup.playCounts, keeping: ["song": 1]), ["song": 1])
        XCTAssertEqual(BackupRestorePolicy.replacement(backup.bookmarks, keeping: ["song": 10.0]), ["song": 10.0])
    }
}
