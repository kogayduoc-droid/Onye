import XCTest
@testable import Onye

final class PlaylistMissingRemovalTests: XCTestCase {
    func testRemovesOnlyStillMissingAndPreservesOrder() throws {
        let result = try XCTUnwrap(PlaylistMissingRemoval.plan(ids: ["a", "old", "restored", "b"], available: ["a", "restored", "b"], selected: ["old", "restored", "no-longer-in-list"]))
        XCTAssertEqual(result.result, ["a", "restored", "b"])
        XCTAssertEqual(result.removed, 1)
        XCTAssertEqual(result.skipped, 2)
    }
    func testRejectsAmbiguousAndOversizedInputs() {
        XCTAssertNil(PlaylistMissingRemoval.plan(ids: ["x", "x"], available: [], selected: ["x"]))
        XCTAssertNil(PlaylistMissingRemoval.plan(ids: Array(repeating: "x", count: 50_001), available: [], selected: []))
        let tooMany = Set((0...1000).map { String($0) })
        XCTAssertNil(PlaylistMissingRemoval.plan(ids: [], available: [], selected: tooMany))
    }
    func testNoOpAndEmptySelection() throws {
        let plan = try XCTUnwrap(PlaylistMissingRemoval.plan(ids: ["a"], available: [], selected: []))
        XCTAssertEqual(plan.result, ["a"])
        XCTAssertEqual(plan.removed, 0)
        XCTAssertEqual(plan.skipped, 0)
    }
}
