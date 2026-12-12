import Foundation
import XCTest
@testable import Onye

final class DownloadQuotaBackupTests: XCTestCase {
    private func backup(quota: Int?) -> LibraryBackup {
        LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:], downloadQuotaGiB: quota)
    }

    func testAllowedQuotasRoundTrip() throws {
        for value in DownloadQuota.choices {
            let original = backup(quota: value)
            XCTAssertTrue(original.isValid())
            let restored = try JSONDecoder().decode(LibraryBackup.self, from: JSONEncoder().encode(original))
            XCTAssertEqual(restored.downloadQuotaGiB, value)
            XCTAssertTrue(restored.isValid())
        }
    }

    func testOldBackupHasNoQuotaAndInvalidQuotaIsRejected() throws {
        let old = backup(quota: nil)
        let decoded = try JSONDecoder().decode(LibraryBackup.self, from: JSONEncoder().encode(old))
        XCTAssertNil(decoded.downloadQuotaGiB)
        XCTAssertTrue(decoded.isValid())
        XCTAssertFalse(backup(quota: -1).isValid())
        XCTAssertFalse(backup(quota: 99).isValid())
    }
}
