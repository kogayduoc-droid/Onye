import XCTest
@testable import Onye

final class RecentSearchStorageTests: XCTestCase {
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "org.example.onye.recentsearch-tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    func testOptInWriteUpdateAndDisable() throws {
        try withDefaults { defaults in
            XCTAssertEqual(RecentSearchStorage.read(defaults), .session)
            XCTAssertTrue(RecentSearchStorage.write(["a", "b"], expected: .session, defaults: defaults))
            XCTAssertEqual(RecentSearchStorage.read(defaults), .saved(["a", "b"]))
            XCTAssertTrue(RecentSearchStorage.write(["b", "a"], expected: .saved(["a", "b"]), defaults: defaults))
            XCTAssertFalse(RecentSearchStorage.disable(expected: ["a", "b"], defaults: defaults))
            XCTAssertEqual(RecentSearchStorage.read(defaults), .saved(["b", "a"]))
            XCTAssertTrue(RecentSearchStorage.disable(expected: ["b", "a"], defaults: defaults))
            XCTAssertEqual(RecentSearchStorage.read(defaults), .session)
        }
    }
    func testConflictDoesNotOverwriteAndInvalidCannotBeEnabled() throws {
        try withDefaults { defaults in
            defaults.set(["old"], forKey: RecentSearchStorage.key)
            XCTAssertFalse(RecentSearchStorage.write(["new"], expected: .session, defaults: defaults))
            XCTAssertFalse(RecentSearchStorage.write(["new"], expected: .saved(["wrong"]), defaults: defaults))
            XCTAssertEqual(RecentSearchStorage.read(defaults), .saved(["old"]))
            defaults.set(["duplicate", "duplicate"], forKey: RecentSearchStorage.key)
            XCTAssertEqual(RecentSearchStorage.read(defaults), .invalid)
            XCTAssertFalse(RecentSearchStorage.write(["new"], expected: .session, defaults: defaults))
            XCTAssertEqual(RecentSearchStorage.read(defaults), .invalid)
        }
    }
    func testDiscardRequiresIdenticalSnapshotAndIsExplicit() throws {
        try withDefaults { defaults in
            defaults.set("corrupt", forKey: RecentSearchStorage.key)
            let snapshot = try XCTUnwrap(RecentSearchStorage.storedSnapshot(defaults))
            defaults.set("different", forKey: RecentSearchStorage.key)
            XCTAssertFalse(RecentSearchStorage.discardStored(snapshot, defaults: defaults))
            XCTAssertEqual(defaults.string(forKey: RecentSearchStorage.key), "different")
            let newSnapshot = try XCTUnwrap(RecentSearchStorage.storedSnapshot(defaults))
            XCTAssertTrue(RecentSearchStorage.discardStored(newSnapshot, defaults: defaults))
            XCTAssertEqual(RecentSearchStorage.read(defaults), .session)
        }
    }
    func testRejectsInvalidListsAndCaps() throws {
        try withDefaults { defaults in
            XCTAssertFalse(RecentSearchStorage.write([""], expected: .session, defaults: defaults))
            XCTAssertFalse(RecentSearchStorage.write(["a", "a"], expected: .session, defaults: defaults))
            XCTAssertFalse(RecentSearchStorage.write((0...30).map { "\($0)" }, expected: .session, defaults: defaults))
            XCTAssertEqual(RecentSearchStorage.read(defaults), .session)
        }
    }
}
