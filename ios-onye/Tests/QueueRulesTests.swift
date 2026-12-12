import XCTest
@testable import Onye

final class QueueRulesTests: XCTestCase {
    func testInsertNewAndMoveExisting() {
        XCTAssertEqual(QueueRules.placing("x", in: ["a", "b", "c"], current: "a", next: true), ["a", "x", "b", "c"])
        XCTAssertEqual(QueueRules.placing("c", in: ["a", "b", "c"], current: "a", next: true), ["a", "c", "b"])
        XCTAssertEqual(QueueRules.placing("a", in: ["a", "b", "c"], current: "b", next: false), ["b", "c", "a"])
    }
    func testRejectCurrentAndMissingCurrent() {
        XCTAssertNil(QueueRules.placing("a", in: ["a", "b"], current: "a", next: true))
        XCTAssertNil(QueueRules.placing("b", in: ["a", "b"], current: "missing", next: true))
        XCTAssertNil(QueueRules.placing("", in: ["a"], current: "a", next: false))
    }
    func testBatchMovesExistingAndAddsNewInOrder() throws {
        let next = try XCTUnwrap(QueueRules.placingMany(["c", "x", "c", "a"], in: ["a", "b", "c"], current: "a", next: true))
        XCTAssertEqual(next.result, ["a", "c", "x", "b"])
        XCTAssertEqual(next.accepted, ["c", "x"])
        XCTAssertEqual(next.skipped, 2)
        let last = try XCTUnwrap(QueueRules.placingMany(["b", "x"], in: ["a", "b", "c"], current: "a", next: false))
        XCTAssertEqual(last.result, ["a", "c", "b", "x"])
    }
    func testBatchLimitAllowsMovingExistingItems() throws {
        let plan = try XCTUnwrap(QueueRules.placingMany(["x", "b"], in: ["a", "b"], current: "a", next: true, limit: 2))
        XCTAssertEqual(plan.result, ["a", "b"])
        XCTAssertEqual(plan.accepted, ["b"])
        XCTAssertEqual(plan.overLimit, 1)
        XCTAssertNil(QueueRules.placingMany(["x"], in: ["a"], current: "z", next: true))
    }
    func testBatchHardCap() throws {
        let candidates = (0..<1_001).map { "s\($0)" }
        let plan = try XCTUnwrap(QueueRules.placingMany(candidates, in: ["current"], current: "current", next: false))
        XCTAssertEqual(plan.accepted.count, 1_000)
        XCTAssertEqual(plan.overLimit, 1)
    }
    func testDistinctServerOccurrencesRemainDistinct() throws {
        let plan = try XCTUnwrap(QueueRules.placingMany(["subsonic:song", "subsonic:song-occurrence-1"],
            in: ["local", "subsonic:song", "after"], current: "local", next: true))
        XCTAssertEqual(plan.result, ["local", "subsonic:song", "subsonic:song-occurrence-1", "after"])
        XCTAssertEqual(plan.accepted.count, 2)
    }
    func testFilteredOutEntriesIncludedInSkippedCount() throws {
        let plan = try XCTUnwrap(QueueRules.placingMany(["current", "new"], in: ["current"], current: "current", next: true))
            .includingFilteredOut(2)
        XCTAssertEqual(plan.accepted, ["new"])
        XCTAssertEqual(plan.skipped, 3)
        XCTAssertEqual(plan.overLimit, 0)
        XCTAssertEqual(plan.result, ["current", "new"])
    }
    func testSingleAdditionHonorsCapacityButMovingExistingIsAllowed() {
        XCTAssertNil(QueueRules.placing("c", in: ["a", "b"], current: "a", next: true, limit: 2))
        XCTAssertEqual(QueueRules.placing("b", in: ["a", "b"], current: "a", next: true, limit: 2), ["a", "b"])
        XCTAssertNil(QueueRules.placing("b", in: ["a", "b"], current: "a", next: true, limit: 0))
    }
    func testRejectsMalformedExistingQueueBeforeMutating() {
        XCTAssertNil(QueueRules.placing("b", in: ["a", "a"], current: "a", next: true))
        XCTAssertNil(QueueRules.placingMany(["b"], in: ["a", "a"], current: "a", next: false))
        XCTAssertNil(QueueRules.placingMany(["b"], in: ["a", ""], current: "a", next: true))
        XCTAssertNil(QueueRules.placing("b", in: ["a", ""], current: "a", next: true))
    }
    func testQueueMoveValidatesIndices() {
        XCTAssertTrue(QueueRules.canMove(count: 3, source: IndexSet([0, 2]), destination: 3))
        XCTAssertFalse(QueueRules.canMove(count: 3, source: IndexSet(integer: 3), destination: 0))
        XCTAssertFalse(QueueRules.canMove(count: 3, source: IndexSet(integer: 0), destination: 4))
        XCTAssertFalse(QueueRules.canMove(count: 3, source: [], destination: 0))
        XCTAssertFalse(QueueRules.canMove(count: -1, source: IndexSet(integer: 0), destination: 0))
    }
    func testRemovalMapsIDsAgainstCurrentQueueAndKeepsCurrent() {
        let offsets = QueueRules.removalOffsets(ids: ["b", "c", "missing"], current: "b", queue: ["c", "a", "b"])
        XCTAssertEqual(offsets, IndexSet(integer: 0))
        XCTAssertTrue(QueueRules.removalOffsets(ids: ["not-present"], current: "a", queue: ["a", "b"]).isEmpty)
        XCTAssertEqual(QueueRules.removalOffsets(ids: ["b"], current: nil, queue: ["a", "b"]), IndexSet(integer: 1))
    }
}

extension QueueRulesTests {
    func testInitialQueueDeduplicatesAndKeepsOccurrencesWithDifferentIDs() throws {
        let plan = try XCTUnwrap(QueueRules.initialQueue(["a", "b", "a", "b-occurrence-1", ""], current: "b"))
        XCTAssertEqual(plan.ids, ["a", "b", "b-occurrence-1"])
        XCTAssertEqual(plan.duplicates, 1)
        XCTAssertEqual(plan.invalid, 1)
        XCTAssertEqual(plan.omitted, 0)
    }
    func testInitialQueueKeepsSelectedBeyondLimitOrOutsideInput() throws {
        let beyond = try XCTUnwrap(QueueRules.initialQueue(["a", "b", "c", "d"], current: "d", limit: 2))
        XCTAssertEqual(beyond.ids, ["a", "d"])
        XCTAssertEqual(beyond.omitted, 2)
        let missing = try XCTUnwrap(QueueRules.initialQueue(["a", "b"], current: "x", limit: 2))
        XCTAssertEqual(missing.ids, ["x", "a"])
        XCTAssertEqual(missing.omitted, 1)
        let only = try XCTUnwrap(QueueRules.initialQueue(["a", "b"], current: "b", limit: 1))
        XCTAssertEqual(only.ids, ["b"])
        XCTAssertEqual(only.omitted, 1)
        XCTAssertNil(QueueRules.initialQueue(["a"], current: "", limit: 1))
        XCTAssertNil(QueueRules.initialQueue(["a"], current: "a", limit: 0))
    }
}
