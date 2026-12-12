import XCTest
@testable import Onye

final class QueueRevisionTests: XCTestCase {
    func testChangeThenRevertDoesNotReviveOldPreview() {
        var revision = QueueRevision()
        let original = revision
        var queue = ["current", "a", "b"]
        queue.swapAt(1, 2); revision = revision.next()
        queue.swapAt(1, 2); revision = revision.next()
        XCTAssertEqual(queue, ["current", "a", "b"])
        XCTAssertFalse(revision.matches(original))
        XCTAssertTrue(revision.matches(revision))
    }
    func testShuffleOrCurrentChangeInvalidatesCapturedTokenEvenIfReverted() {
        var revision = QueueRevision()
        let captured = revision
        revision = revision.next()
        revision = revision.next()
        XCTAssertFalse(revision.matches(captured))
    }
    func testMalformedQueuesAreRejected() {
        let current = LibrarySortKey(id: "c", filename: "c", title: "C", artist: nil, album: nil)
        let empty = LibrarySortKey(id: "", filename: "", title: "A", artist: nil, album: nil)
        XCTAssertNil(QueueSortPolicy.plan(keys: [current, empty], current: "c", order: .title))
        XCTAssertNil(QueueBatchRemoval.plan(queue: ["c", ""], current: "c", selected: [""]))
        XCTAssertFalse(QueueSortPolicy.mayApply(expected: ["c", ""], proposed: ["c", ""], current: "c", actual: ["c", ""], actualCurrent: "c", shuffle: false))
    }
}
