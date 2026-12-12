import XCTest
@testable import Onye

final class PlaylistRelinkTests: XCTestCase {
    func testReplacementPreservesPositionAndSnapshot() throws {
        let id = UUID()
        let plan = try XCTUnwrap(PlaylistRelinkPolicy.plan(playlistID: id, ids: ["a", "missing", "b"], available: ["a", "b", "new"], missing: "missing", replacement: "new"))
        XCTAssertEqual(plan.after, ["a", "new", "b"])
        XCTAssertTrue(PlaylistRelinkPolicy.stillValid(plan, ids: plan.before, available: ["a", "b", "new"]))
        XCTAssertFalse(PlaylistRelinkPolicy.stillValid(plan, ids: ["b", "missing", "a"], available: ["a", "b", "new"]))
        XCTAssertFalse(PlaylistRelinkPolicy.stillValid(plan, ids: plan.before, available: ["a", "b", "new", "missing"]))
        XCTAssertFalse(PlaylistRelinkPolicy.stillValid(plan, ids: plan.before, available: ["a", "b"]))
    }
    func testInvalidOrAmbiguousPlansAreRejected() {
        let id = UUID()
        func plan(_ ids: [String], _ available: Set<String>, _ old: String, _ new: String) -> PlaylistRelinkPlan? {
            PlaylistRelinkPolicy.plan(playlistID: id, ids: ids, available: available, missing: old, replacement: new)
        }
        XCTAssertNil(plan(["old", "new"], ["new"], "old", "new"))
        XCTAssertNil(plan(["old", "old"], ["new"], "old", "new"))
        XCTAssertNil(plan(["old"], ["old", "new"], "old", "new"))
        XCTAssertNil(plan(["old"], [], "old", "new"))
        XCTAssertNil(plan(["old"], ["new"], "other", "new"))
        XCTAssertNil(plan(["old"], [""], "old", ""))
        XCTAssertNil(plan(["old"], [String(repeating: "x", count: 2001)], "old", String(repeating: "x", count: 2001)))
    }
    func testUndoInvalidatedEvenWhenContentReturns() {
        var undo = PlaylistRemovalUndo(playlistID: UUID(), before: ["old"], expected: ["new"])
        XCTAssertEqual(undo.restoredIDs(current: ["new"]), ["old"])
        undo.invalidated = true
        XCTAssertNil(undo.restoredIDs(current: ["new"]))
    }
}
