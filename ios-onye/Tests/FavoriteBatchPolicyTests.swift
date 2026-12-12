import XCTest
@testable import Onye

final class FavoriteBatchPolicyTests: XCTestCase {
    func testAddCountsDuplicatesMissingAndCapacity() {
        let plan = FavoriteBatchPolicy.apply(existing: ["a"], candidates: ["a", "b", "b", "missing", "c"],
                                             available: ["a", "b", "c"], favorite: true, limit: 2)
        XCTAssertEqual(plan.result, ["a", "b"])
        XCTAssertEqual(plan.changed, 1)
        XCTAssertEqual(plan.unchanged, 2)
        XCTAssertEqual(plan.unavailable, 1)
        XCTAssertEqual(plan.overLimit, 1)
    }
    func testRemoveOnlyExistingAvailableFavorites() {
        let plan = FavoriteBatchPolicy.apply(existing: ["a", "b"], candidates: ["a", "not-favorite", "missing"],
                                             available: ["a", "not-favorite"], favorite: false)
        XCTAssertEqual(plan.result, ["b"])
        XCTAssertEqual(plan.changed, 1)
        XCTAssertEqual(plan.unchanged, 1)
        XCTAssertEqual(plan.unavailable, 1)
    }
    func testMaximumBatchAndInvalidID() {
        let names = (0...1_000).map { "\($0).mp3" }
        let plan = FavoriteBatchPolicy.apply(existing: [], candidates: names, available: Set(names), favorite: true)
        XCTAssertEqual(plan.changed, 1_000)
        XCTAssertEqual(plan.overLimit, 1)
        let invalid = FavoriteBatchPolicy.apply(existing: [], candidates: [""], available: [""], favorite: true)
        XCTAssertEqual(invalid.unavailable, 1)
    }
}
