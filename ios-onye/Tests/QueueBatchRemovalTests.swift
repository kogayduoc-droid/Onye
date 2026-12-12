import XCTest
@testable import Onye

final class QueueBatchRemovalTests: XCTestCase {
    func testProtectCurrentAndCountMissing() throws {
        let plan = try XCTUnwrap(QueueBatchRemoval.plan(queue: ["a", "b", "c"], current: "b", selected: ["a", "b", "missing"]))
        XCTAssertEqual(plan.removal, Set(["a"]))
        XCTAssertEqual(plan.skipped, 2)
        XCTAssertTrue(QueueBatchRemoval.canApply(plan, queue: ["a", "b", "c"], current: "b"))
        XCTAssertFalse(QueueBatchRemoval.canApply(plan, queue: ["a", "b", "c"], current: "a"))
        XCTAssertFalse(QueueBatchRemoval.canApply(plan, queue: ["c", "b", "a"], current: "b"))
        XCTAssertFalse(QueueBatchRemoval.canApply(plan, queue: ["a", "b"], current: "b"))
    }
    func testLimitsAndInvalidQueues() throws {
        XCTAssertNil(QueueBatchRemoval.plan(queue: ["a", "a"], current: "a", selected: ["a"]))
        XCTAssertNil(QueueBatchRemoval.plan(queue: ["a"], current: "missing", selected: ["a"]))
        XCTAssertNil(QueueBatchRemoval.plan(queue: ["a"], current: "a", selected: []))
        XCTAssertNil(QueueBatchRemoval.plan(queue: ["a"], current: "a", selected: Set((0...1000).map(String.init))))
        let plan = try XCTUnwrap(QueueBatchRemoval.plan(queue: ["a"], current: "a", selected: ["a"]))
        XCTAssertTrue(plan.removal.isEmpty)
        XCTAssertFalse(QueueBatchRemoval.canApply(plan, queue: ["a"], current: "a"))
    }
    func testApplyRejectsForgedDuplicateOrEmptyQueueEvenWithMatchingSnapshot() {
        let duplicate = QueueBatchRemovalPlan(original: ["current", "a", "a"], current: "current", removal: ["a"], skipped: 0)
        XCTAssertFalse(QueueBatchRemoval.canApply(duplicate, queue: duplicate.original, current: "current"))
        let emptyID = QueueBatchRemovalPlan(original: ["current", "", "a"], current: "current", removal: ["a"], skipped: 0)
        XCTAssertFalse(QueueBatchRemoval.canApply(emptyID, queue: emptyID.original, current: "current"))
        let missing = QueueBatchRemovalPlan(original: ["current", "a"], current: "current", removal: ["missing"], skipped: 0)
        XCTAssertFalse(QueueBatchRemoval.canApply(missing, queue: missing.original, current: "current"))
    }

}

extension QueueBatchRemovalTests {
    func testUndoAcceptsOnlyUnchangedQueueAndPlaybackAnchor() {
        let original = ["a", "current", "b", "c"]
        let after = ["current", "c"]
        func valid(_ actual: [String], _ current: String?, _ shuffle: Bool, _ removed: [String] = ["a", "b"]) -> Bool {
            QueueBatchRemoval.canUndo(original: original, after: after, removed: removed,
                                      current: "current", actual: actual, actualCurrent: current, shuffle: shuffle)
        }
        XCTAssertTrue(valid(after, "current", false))
        XCTAssertFalse(valid(after, "current", true))
        XCTAssertFalse(valid(after, "c", false))
        XCTAssertFalse(valid(["c", "current"], "current", false))
        XCTAssertFalse(valid(after, "current", false, ["a"]))
        XCTAssertFalse(valid(after, "current", false, ["a", "current"]))
        XCTAssertFalse(valid(after, "current", false, ["a", "a", "b"]))
        XCTAssertFalse(valid(after, "current", false, ["a", "b", "unknown"]))
        XCTAssertFalse(QueueBatchRemoval.canUndo(original: ["current", ""], after: ["current"], removed: [""], current: "current", actual: ["current"], actualCurrent: "current", shuffle: false))
    }
}
