import Foundation
import XCTest
@testable import Onye

final class BackupStorageAuditTests: XCTestCase {
    func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "onye.storage.audit." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }
    func testMissingAndValidStoredValuesAreAccepted() throws {
        try withDefaults { defaults in
            XCTAssertTrue(BackupStorageAudit.problems(defaults: defaults).isEmpty)
            let list = [LocalPlaylist(id: UUID(), name: "Test", trackIDs: ["song.mp3"])]
            defaults.set(try JSONEncoder().encode(list), forKey: "onye.playlists")
            defaults.set(["song.mp3"], forKey: "onye.favorites")
            defaults.set("hello", forKey: "onye.lrc.c29uZw==")
            defaults.set(1.5, forKey: "onye.lrc.offset.c29uZw==")
            XCTAssertTrue(BackupStorageAudit.problems(defaults: defaults).isEmpty)
        }
    }
    func testReportsCorruptWithoutModifyingStorage() throws {
        try withDefaults { defaults in
            defaults.set(Data("bad".utf8), forKey: "onye.playlists")
            defaults.set("not an array", forKey: "onye.favorites")
            defaults.set(12, forKey: "onye.lrc.c29uZw==")
            defaults.set(true, forKey: "onye.lrc.offset.c29uZw==")
            let issues = BackupStorageAudit.problems(defaults: defaults)
            XCTAssertTrue(issues.contains("Playlist"))
            XCTAssertTrue(issues.contains("Yêu thích"))
            XCTAssertTrue(issues.contains("Lời bài hát"))
            XCTAssertTrue(issues.contains("Độ trễ lời"))
            XCTAssertEqual(defaults.data(forKey: "onye.playlists"), Data("bad".utf8))
            XCTAssertEqual(defaults.string(forKey: "onye.favorites"), "not an array")
        }
    }
    func testRejectsInvalidSemanticData() throws {
        try withDefaults { defaults in
            defaults.set(try JSONEncoder().encode(["song.mp3": -5]), forKey: "onye.playCounts")
            defaults.set(try JSONEncoder().encode(["song.mp3": -1.0]), forKey: "onye.bookmarks")
            let issues = BackupStorageAudit.problems(defaults: defaults)
            XCTAssertTrue(issues.contains("Lượt nghe"))
            XCTAssertTrue(issues.contains("Dấu vị trí"))
        }
    }
}
