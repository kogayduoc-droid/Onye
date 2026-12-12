import Foundation
import XCTest
@testable import Onye

final class StorageRecoveryTests: XCTestCase {
    func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "onye.storage.recovery." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }
    func testClearsOnlyFaultsAfterExactSnapshot() throws {
        try withDefaults { defaults in
            defaults.set("wrong type", forKey: "onye.playlists")
            defaults.set(["good.mp3"], forKey: "onye.favorites")
            defaults.set(42, forKey: "onye.lrc.dGVzdA==")
            defaults.set("secret", forKey: "onye.server.password")
            let issues = BackupStorageAudit.issues(defaults: defaults)
            let keys = Set(issues.map(\.key))
            XCTAssertEqual(keys, ["onye.playlists", "onye.lrc.dGVzdA=="])
            let raw = RawStorageArchive.snapshot(defaults: defaults)
            _ = try RawStorageArchive.make(snapshot: raw)
            let snapshot = NSDictionary(dictionary: raw)
            XCTAssertTrue(StorageRecovery.clearFaults(defaults: defaults, expectedSnapshot: snapshot, expectedKeys: keys))
            XCTAssertNil(defaults.object(forKey: "onye.playlists"))
            XCTAssertNil(defaults.object(forKey: "onye.lrc.dGVzdA=="))
            XCTAssertEqual(defaults.stringArray(forKey: "onye.favorites"), ["good.mp3"])
            XCTAssertEqual(defaults.string(forKey: "onye.server.password"), "secret")
            XCTAssertTrue(BackupStorageAudit.problems(defaults: defaults).isEmpty)
        }
    }
    func testSnapshotComparisonDoesNotConflateBooleanAndNumber() {
        XCTAssertFalse(StorageRecovery.sameValue(["x": NSNumber(value: true)], ["x": NSNumber(value: 1)]))
        XCTAssertFalse(StorageRecovery.sameValue(["x": [NSNumber(value: true)]], ["x": [NSNumber(value: 1)]]))
        XCTAssertTrue(StorageRecovery.sameValue(["x": Data([1, 2])], ["x": Data([1, 2])]))
    }
    func testChangedDataOrKeysNeverClears() throws {
        try withDefaults { defaults in
            defaults.set("wrong", forKey: "onye.playlists")
            let snapshot = NSDictionary(dictionary: RawStorageArchive.snapshot(defaults: defaults))
            let keys = Set(BackupStorageAudit.issues(defaults: defaults).map(\.key))
            defaults.set("newer", forKey: "onye.playlists")
            XCTAssertFalse(StorageRecovery.clearFaults(defaults: defaults, expectedSnapshot: snapshot, expectedKeys: keys))
            XCTAssertEqual(defaults.string(forKey: "onye.playlists"), "newer")
            let current = NSDictionary(dictionary: RawStorageArchive.snapshot(defaults: defaults))
            XCTAssertFalse(StorageRecovery.clearFaults(defaults: defaults, expectedSnapshot: current, expectedKeys: ["onye.favorites"]))
            XCTAssertFalse(StorageRecovery.clearFaults(defaults: defaults, expectedSnapshot: current, expectedKeys: []))
        }
    }
}
