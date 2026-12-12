import Foundation
import XCTest
@testable import Onye

final class StaleDownloadCleanupTests: XCTestCase {
    func testOnlyRecognizedOldNamesAreEligible() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let name = "onye-download-" + UUID().uuidString
        XCTAssertTrue(StaleDownloadCleanup.eligible(name: name, modified: now.addingTimeInterval(-StaleDownloadCleanup.minimumAge), now: now))
        XCTAssertFalse(StaleDownloadCleanup.eligible(name: name, modified: now, now: now))
        XCTAssertFalse(StaleDownloadCleanup.eligible(name: name, modified: nil, now: now))
        XCTAssertFalse(StaleDownloadCleanup.eligible(name: name + ".mp3", modified: .distantPast, now: now))
        XCTAssertFalse(StaleDownloadCleanup.eligible(name: "onye-download-not-a-uuid", modified: .distantPast, now: now))
        XCTAssertFalse(StaleDownloadCleanup.eligible(name: name, modified: now.addingTimeInterval(100), now: now))
    }

    func testCleanupLeavesRecentAndUnrelatedFiles() throws {
        let manager = FileManager.default
        let dir = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: dir) }
        let old = dir.appendingPathComponent("onye-download-" + UUID().uuidString)
        let recent = dir.appendingPathComponent("onye-download-" + UUID().uuidString)
        let other = dir.appendingPathComponent("song.mp3")
        for url in [old, recent, other] { XCTAssertTrue(manager.createFile(atPath: url.path, contents: Data([1]))) }
        let now = Date()
        try manager.setAttributes([.modificationDate: now.addingTimeInterval(-8 * 86400)], ofItemAtPath: old.path)
        try manager.setAttributes([.modificationDate: now.addingTimeInterval(-8 * 86400)], ofItemAtPath: other.path)
        XCTAssertEqual(StaleDownloadCleanup.clean(directory: dir, now: now), 1)
        XCTAssertFalse(manager.fileExists(atPath: old.path))
        XCTAssertTrue(manager.fileExists(atPath: recent.path))
        XCTAssertTrue(manager.fileExists(atPath: other.path))
    }
}
