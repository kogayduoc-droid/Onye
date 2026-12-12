import XCTest
@testable import Onye

final class OfflineStorageTests: XCTestCase {
    func testTotalAndUnavailableFiles() {
        let summary = OfflineStorageSummary.summarize([20, nil, 0, -1, 30])
        XCTAssertEqual(summary.bytes, 50)
        XCTAssertEqual(summary.unreadableCount, 2)
    }
    func testOverflowDoesNotTrap() {
        let summary = OfflineStorageSummary.summarize([Int64.max, 1, nil])
        XCTAssertEqual(summary.bytes, Int64.max)
        XCTAssertEqual(summary.unreadableCount, 2)
    }
    func testEmptyList() {
        let summary = OfflineStorageSummary.summarize([])
        XCTAssertEqual(summary.bytes, 0)
        XCTAssertEqual(summary.unreadableCount, 0)
    }
    func testStorageSortPutsUnknownSizesLastAndUsesTitleTies() {
        let items = [StorageSortKey(id: "c", title: "C", size: nil),
                     StorageSortKey(id: "b", title: "B", size: 100),
                     StorageSortKey(id: "a", title: "A", size: 100),
                     StorageSortKey(id: "d", title: "D", size: 0),
                     StorageSortKey(id: "e", title: "E", size: -1)]
        XCTAssertEqual(items.sorted { StorageSortRules.less($0, $1, by: .largest) }.map(\.id), ["a", "b", "d", "c", "e"])
        XCTAssertEqual(items.sorted { StorageSortRules.less($0, $1, by: .smallest) }.map(\.id), ["d", "a", "b", "c", "e"])
        XCTAssertEqual(items.sorted { StorageSortRules.less($0, $1, by: .name) }.map(\.id), ["a", "b", "c", "d", "e"])
        XCTAssertFalse(StorageSortRules.less(items[0], items[0], by: .largest))
    }
}
