import XCTest
@testable import Onye

final class QueueBatchMoveTests: XCTestCase {
    func testMoveMaintainsQueueOrderAndProtectsCurrent() throws {
        let ids = ["a", "b", "current", "c", "d"]
        let plan = try XCTUnwrap(QueueBatchMove.plan(queue: ids, current: "current", selected: ["a", "d", "current", "missing"], next: true, shuffle: false))
        XCTAssertEqual(plan.chosen, ["a", "d"])
        XCTAssertEqual(plan.result, ["b", "current", "a", "d", "c"])
        XCTAssertEqual(plan.skipped, 2)
        XCTAssertTrue(QueueBatchMove.canApply(plan, queue: ids, current: "current", shuffle: false))
        XCTAssertFalse(QueueBatchMove.canApply(plan, queue: ids, current: "current", shuffle: true))
        XCTAssertFalse(QueueBatchMove.canApply(plan, queue: ids, current: "b", shuffle: false))
        XCTAssertFalse(QueueBatchMove.canApply(plan, queue: Array(ids.reversed()), current: "current", shuffle: false))
        XCTAssertTrue(QueueBatchMove.canUndo(plan, queue: plan.result, current: "current", shuffle: false))
        XCTAssertFalse(QueueBatchMove.canUndo(plan, queue: plan.result, current: "current", shuffle: true))
    }
    func testMoveToEndAndInvalidSelection() throws {
        let plan = try XCTUnwrap(QueueBatchMove.plan(queue: ["a", "current", "b", "c"], current: "current", selected: ["a", "b"], next: false, shuffle: true))
        XCTAssertEqual(plan.result, ["current", "c", "a", "b"])
        XCTAssertTrue(QueueBatchMove.canApply(plan, queue: plan.original, current: "current", shuffle: true))
        XCTAssertNil(QueueBatchMove.plan(queue: ["a", "a"], current: "a", selected: ["a"], next: true, shuffle: false))
        XCTAssertNil(QueueBatchMove.plan(queue: ["a"], current: "a", selected: [], next: true, shuffle: false))
        XCTAssertNil(QueueBatchMove.plan(queue: ["a"], current: "a", selected: Set((0...1000).map { String($0) }), next: true, shuffle: false))
        let onlyCurrent = try XCTUnwrap(QueueBatchMove.plan(queue: ["a"], current: "a", selected: ["a"], next: true, shuffle: false))
        XCTAssertFalse(QueueBatchMove.canApply(onlyCurrent, queue: ["a"], current: "a", shuffle: false))
    }
}
