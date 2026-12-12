import XCTest
@testable import Onye

final class LibraryRulesTests: XCTestCase {
    func testUniquePreservesFirstOrder() {
        XCTAssertEqual(LibraryRules.unique(["b", "a", "b", "c", "a"], key: { $0 }), ["b", "a", "c"])
    }
    func testOccurrenceIndicesPreserveDuplicatePositions() {
        XCTAssertEqual(LibraryRules.occurrenceIndices(["a", "b", "a", "a", "b"]), [0, 0, 1, 2, 1])
        XCTAssertEqual(LibraryRules.occurrenceIndices([String]()), [])
    }
    func testMovePreservesMissingReferences() {
        let original = ["a", "missing", "b", "c"]
        XCTAssertEqual(LibraryRules.moveVisible(ids: original, available: ["a", "b", "c"], source: IndexSet(integer: 0), destination: 3), ["b", "missing", "c", "a"])
    }
    func testMoveMultiplePreservesOrder() {
        XCTAssertEqual(LibraryRules.moveVisible(ids: ["a", "b", "c", "d"], available: ["a", "b", "c", "d"], source: IndexSet([1, 2]), destination: 4), ["a", "d", "b", "c"])
    }
    func testInvalidMoveDoesNotModifyData() {
        let original = ["a", "b"]
        XCTAssertEqual(LibraryRules.moveVisible(ids: original, available: ["a", "b"], source: IndexSet(integer: 9), destination: 0), original)
        XCTAssertEqual(LibraryRules.moveVisible(ids: original, available: ["a", "b"], source: IndexSet(integer: 0), destination: 3), original)
    }
    func testNoopMoveNeverMovesMissingReferences() {
        let original = ["missing1", "a", "missing2", "b", "missing3"]
        XCTAssertEqual(LibraryRules.moveVisible(ids: original, available: ["a", "b"], source: [], destination: 0), original)
        XCTAssertEqual(LibraryRules.moveVisible(ids: original, available: ["a", "b"], source: IndexSet(integer: 0), destination: 1), original)
        XCTAssertEqual(LibraryRules.moveVisible(ids: original, available: ["a", "b"], source: IndexSet(integer: 1), destination: 0), ["missing1", "b", "missing2", "a", "missing3"])
    }
}
