import XCTest
@testable import Onye

final class BatchOverrideUndoTests: XCTestCase {
    func testRestoresOnlyUnchangedRecords() throws {
        let oldA = TrackOverride(artist: "Before", album: "Album")
        let newA = TrackOverride(artist: "After", album: "Album")
        let newB = TrackOverride(artist: "After")
        let before = ["a": oldA]
        let after = ["a": newA, "b": newB, "missing": newB]
        let undo = try XCTUnwrap(BatchOverrideUndo.capture(ids: ["a", "b", "missing", "a"], before: before, after: after))
        let current = ["a": newA, "b": TrackOverride(artist: "Edited later"), "missing": newB]
        let plan = undo.plan(current: current, available: ["a", "b"])
        XCTAssertEqual(plan.values["a"], oldA)
        XCTAssertEqual(plan.values["b"]?.artist, "Edited later")
        XCTAssertEqual(plan.restored, 1)
        XCTAssertEqual(plan.conflict, 1)
        XCTAssertEqual(plan.unavailable, 1)
    }
    func testDeleteCreatedValueAndCapacity() throws {
        let original = ["a": TrackOverride(genre: "Pop")]
        let after = ["b": TrackOverride(artist: "Artist")]
        let undo = try XCTUnwrap(BatchOverrideUndo.capture(ids: ["a", "b"], before: original, after: after))
        let limited = undo.plan(current: after, available: ["a", "b"], limit: 1)
        XCTAssertEqual(limited.overLimit, 1)
        XCTAssertEqual(limited.restored, 1)
        XCTAssertNil(limited.values["b"])
        let normal = undo.plan(current: after, available: ["a", "b"], limit: 2)
        XCTAssertEqual(normal.values, original)
    }
    func testEmptyCapture() {
        XCTAssertNil(BatchOverrideUndo.capture(ids: ["a"], before: [:], after: [:]))
    }
}
