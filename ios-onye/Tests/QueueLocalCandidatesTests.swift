import XCTest
@testable import Onye

final class QueueLocalCandidatesTests: XCTestCase {
    func testFiltersUnavailableRemoteCollisionsAndAmbiguousLibraryIDs() {
        let input = [QueueLocalCandidate(id: "a", isLocal: true, matchesSnapshot: true), QueueLocalCandidate(id: "missing", isLocal: true, matchesSnapshot: true),
                     QueueLocalCandidate(id: "server", isLocal: false, matchesSnapshot: false), QueueLocalCandidate(id: "collision", isLocal: true, matchesSnapshot: true),
                     QueueLocalCandidate(id: "ambiguous", isLocal: true, matchesSnapshot: true), QueueLocalCandidate(id: "a", isLocal: true, matchesSnapshot: true)]
        let result = QueueLocalCandidates.plan(input, localLibraryIDs: ["a", "collision", "ambiguous", "ambiguous"], remoteQueueIDs: ["collision"])
        XCTAssertEqual(result.ids, ["a", "a"])
        XCTAssertEqual(result.skipped, 4)
        XCTAssertEqual(result.beyondBatch, 0)
        let queue = QueueRules.placingMany(result.ids, in: ["current"], current: "current", next: true)
        XCTAssertEqual(queue?.accepted, ["a"])
        XCTAssertEqual(queue?.skipped, 1)
    }

    func testBatchLimitAppliedBeforeFiltering() {
        let input = (0..<1_001).map { QueueLocalCandidate(id: "\($0)", isLocal: true, matchesSnapshot: true) }
        let result = QueueLocalCandidates.plan(input, localLibraryIDs: ["1000"], remoteQueueIDs: [])
        XCTAssertEqual(result.ids, [])
        XCTAssertEqual(result.skipped, 1_000)
        XCTAssertEqual(result.beyondBatch, 1)
    }

    func testLimitsCombineWithoutLosingInputAccounting() throws {
        let input = (0..<1_002).map { QueueLocalCandidate(id: "\($0)", isLocal: true, matchesSnapshot: true) }
        let filtered = QueueLocalCandidates.plan(input, localLibraryIDs: ["0", "1"], remoteQueueIDs: [])
        let queue = try XCTUnwrap(QueueRules.placingMany(filtered.ids, in: ["current"], current: "current", next: false, limit: 2))
        XCTAssertEqual(queue.accepted, ["0"])
        XCTAssertEqual(queue.accepted.count + queue.skipped + filtered.skipped + queue.overLimit + filtered.beyondBatch, input.count)
    }
    func testRejectsStaleURLsBeforeBatchLimit() {
        let input = [QueueLocalCandidate(id: "same", isLocal: true, matchesSnapshot: false),
                     QueueLocalCandidate(id: "good", isLocal: true, matchesSnapshot: true)]
        let plan = QueueLocalCandidates.plan(input, localLibraryIDs: ["same", "good"], remoteQueueIDs: [])
        XCTAssertEqual(plan.ids, ["good"])
        XCTAssertEqual(plan.skipped, 1)
    }

}
