import XCTest
@testable import Onye

final class PlaylistOrderLockTests: XCTestCase {
    func testDraggingRequiresUnlockAndNoSearch() {
        XCTAssertFalse(PlaylistOrderLock.canDrag(locked: true, searching: false))
        XCTAssertFalse(PlaylistOrderLock.canDrag(locked: true, searching: true))
        XCTAssertFalse(PlaylistOrderLock.canDrag(locked: false, searching: true))
        XCTAssertTrue(PlaylistOrderLock.canDrag(locked: false, searching: false))
    }

    func testAbsentOrMalformedPreferenceDefaultsToLocked() throws {
        let suite = "org.example.onye.orderlock-tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertTrue(PlaylistOrderLock.isLocked(defaults: defaults))
        defaults.set("invalid", forKey: PlaylistOrderLock.key)
        XCTAssertTrue(PlaylistOrderLock.isLocked(defaults: defaults))
        defaults.set(false, forKey: PlaylistOrderLock.key)
        XCTAssertFalse(PlaylistOrderLock.isLocked(defaults: defaults))
        defaults.set(true, forKey: PlaylistOrderLock.key)
        XCTAssertTrue(PlaylistOrderLock.isLocked(defaults: defaults))
    }

    func testMoveAndUndoKeepMissingSlotsAndRejectLaterChange() {
        let before = ["missing", "a", "b", "other-missing", "c"]
        let moved = LibraryRules.moveVisible(ids: before, available: ["a", "b", "c"], source: IndexSet(integer: 0), destination: 3)
        XCTAssertEqual(moved, ["missing", "b", "c", "other-missing", "a"])
        let undo = PlaylistRemovalUndo(playlistID: UUID(), before: before, expected: moved)
        XCTAssertEqual(undo.restoredIDs(current: moved), before)
        XCTAssertNil(undo.restoredIDs(current: moved + ["new"]))
    }
}
