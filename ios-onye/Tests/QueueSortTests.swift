import XCTest
@testable import Onye

final class QueueSortTests: XCTestCase {
    private func key(_ id: String, _ title: String, _ artist: String? = nil) -> LibrarySortKey {
        LibrarySortKey(id: id, filename: id, title: title, artist: artist, album: nil)
    }
    func testSortOnlyUpcomingAndKeepsPrefix() throws {
        let keys = [key("p", "Z"), key("current", "Y"), key("b", "B"), key("a", "A")]
        let plan = try XCTUnwrap(QueueSortPolicy.plan(keys: keys, current: "current", order: .title))
        XCTAssertEqual(plan.original, ["p", "current", "b", "a"])
        XCTAssertEqual(plan.sorted, ["p", "current", "a", "b"])
        XCTAssertEqual(plan.affected, 2)
        XCTAssertTrue(QueueSortPolicy.mayApply(expected: plan.original, proposed: plan.sorted, current: plan.current, actual: plan.original, actualCurrent: "current", shuffle: false))
        XCTAssertTrue(QueueSortPolicy.mayApply(expected: plan.sorted, proposed: plan.original, current: plan.current, actual: plan.sorted, actualCurrent: "current", shuffle: false))
    }
    func testStaleAndUnsafeProposalsAreRejected() throws {
        let keys = [key("p", "P"), key("c", "C"), key("a", "A"), key("b", "B")]
        let plan = try XCTUnwrap(QueueSortPolicy.plan(keys: keys, current: "c", order: .title))
        func accept(_ proposed: [String], _ actual: [String], _ current: String?, _ shuffle: Bool) -> Bool {
            QueueSortPolicy.mayApply(expected: plan.original, proposed: proposed, current: "c", actual: actual, actualCurrent: current, shuffle: shuffle)
        }
        XCTAssertFalse(accept(plan.sorted, plan.original, "c", true))
        XCTAssertFalse(accept(plan.sorted, plan.original, "a", false))
        XCTAssertFalse(accept(plan.sorted, ["c", "p", "a", "b"], "c", false))
        XCTAssertFalse(accept(["a", "c", "p", "b"], plan.original, "c", false))
        XCTAssertFalse(accept(["p", "c", "a", "a"], plan.original, "c", false))
        XCTAssertNil(QueueSortPolicy.plan(keys: [key("a", "A"), key("a", "B")], current: "a", order: .artist))
        XCTAssertNil(QueueSortPolicy.plan(keys: keys, current: "missing", order: .album))
    }
}
