import XCTest
@testable import Onye

final class MetadataBatchPolicyTests: XCTestCase {
    func testEmptyBatchNeverFlushes() {
        XCTAssertFalse(MetadataBatchPolicy.shouldFlush(count: 0, elapsed: 1, containsPlayingTrack: true))
    }
    func testSmallBatchWaits() {
        XCTAssertFalse(MetadataBatchPolicy.shouldFlush(count: 5, elapsed: 0.1, containsPlayingTrack: false))
    }
    func testFlushByCountTimeOrCurrentTrack() {
        XCTAssertTrue(MetadataBatchPolicy.shouldFlush(count: 12, elapsed: 0, containsPlayingTrack: false))
        XCTAssertTrue(MetadataBatchPolicy.shouldFlush(count: 1, elapsed: 0.25, containsPlayingTrack: false))
        XCTAssertTrue(MetadataBatchPolicy.shouldFlush(count: 1, elapsed: 0, containsPlayingTrack: true))
    }
    func testRefreshPlanKeepsOrderAndCountsInvalid() {
        let plan = MetadataBatchPolicy.refreshPlan(candidates: ["b", "a", "b", "missing", ""], available: ["a", "b"])
        XCTAssertEqual(plan.ids, ["b", "a"])
        XCTAssertEqual(plan.skipped, 3)
        XCTAssertEqual(plan.overLimit, 0)
    }
    func testRefreshBatchLimit() {
        let ids = (0..<1_001).map { "song-\($0)" }
        let plan = MetadataBatchPolicy.refreshPlan(candidates: ids, available: Set(ids))
        XCTAssertEqual(plan.ids.count, 1_000)
        XCTAssertEqual(plan.overLimit, 1)
        XCTAssertEqual(plan.skipped, 0)
    }
}
