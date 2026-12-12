import XCTest
@testable import Onye

final class BulkDownloadRulesTests: XCTestCase {
    func testKeepsOrderAndSkipsDuplicates() {
        XCTAssertEqual(BulkDownloadRules.uniqueIndices(["a", "b", "a", "c"], limit: 10), [0, 1, 3])
    }
    func testRespectsLimit() {
        XCTAssertEqual(BulkDownloadRules.uniqueIndices(["a", "b", "c"], limit: 2), [0, 1])
        XCTAssertEqual(BulkDownloadRules.uniqueIndices(["a"], limit: 0), [])
    }
}
