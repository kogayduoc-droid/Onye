import XCTest
@testable import Onye

final class SubsonicSearchPagingTests: XCTestCase {
    func testPagesDeduplicateAndAdvanceByRawCount() throws {
        let first = try XCTUnwrap(SubsonicSearchPaging.append(existing: [String](), page: ["a", "b"], offset: 0, pageSize: 2, id: { $0 }))
        XCTAssertEqual(first.items, ["a", "b"])
        XCTAssertEqual(first.offset, 2)
        XCTAssertTrue(first.hasMore)
        let next = try XCTUnwrap(SubsonicSearchPaging.append(existing: first.items, page: ["b", "c"], offset: first.offset, pageSize: 2, id: { $0 }))
        XCTAssertEqual(next.items, ["a", "b", "c"])
        XCTAssertEqual(next.offset, 4)
        XCTAssertTrue(next.hasMore)
        let repeated = try XCTUnwrap(SubsonicSearchPaging.append(existing: next.items, page: ["a", "c"], offset: next.offset, pageSize: 2, id: { $0 }))
        XCTAssertFalse(repeated.hasMore)
        XCTAssertEqual(repeated.items, next.items)
    }
    func testRejectsOversizedPageInvalidIDsAndInconsistentSnapshot() {
        XCTAssertNil(SubsonicSearchPaging.append(existing: [String](), page: ["a", "b", "c"], offset: 0, pageSize: 2, id: { $0 }))
        XCTAssertNil(SubsonicSearchPaging.append(existing: [String](), page: [""], offset: 0, pageSize: 2, id: { $0 }))
        XCTAssertNil(SubsonicSearchPaging.append(existing: [String](), page: [String(repeating: "x", count: 2_001)], offset: 0, pageSize: 2, id: { $0 }))
        XCTAssertNil(SubsonicSearchPaging.append(existing: ["a", "a"], page: ["b"], offset: 2, pageSize: 2, id: { $0 }))
        XCTAssertNil(SubsonicSearchPaging.append(existing: ["a"], page: ["b"], offset: 0, pageSize: 2, id: { $0 }))
        XCTAssertNil(SubsonicSearchPaging.append(existing: [String](), page: ["a"], offset: -1, pageSize: 2, id: { $0 }))
    }
    func testTotalRawCapAndShortFinalPage() throws {
        let before = (0..<9_998).map { "\($0)" }
        let full = try XCTUnwrap(SubsonicSearchPaging.append(existing: before, page: ["x", "y"], offset: 9_998, pageSize: 2, id: { $0 }))
        XCTAssertEqual(full.offset, 10_000)
        XCTAssertTrue(full.reachedLimit)
        XCTAssertFalse(full.hasMore)
        XCTAssertNil(SubsonicSearchPaging.append(existing: before, page: ["x", "y", "z"], offset: 9_998, pageSize: 3, id: { $0 }))
        let short = try XCTUnwrap(SubsonicSearchPaging.append(existing: [String](), page: ["a"], offset: 0, pageSize: 2, id: { $0 }))
        XCTAssertFalse(short.hasMore)
        XCTAssertFalse(short.reachedLimit)
    }
    func testSnapshotDetectsChangeOfQueryOrderAndMembership() {
        let first = SubsonicSearchDisplaySnapshot(activeTerm: "x", input: "x", songIDs: ["a", "b"], artistIDs: [], albumIDs: [])
        let same = SubsonicSearchDisplaySnapshot(activeTerm: "x", input: "x", songIDs: ["a", "b"], artistIDs: [], albumIDs: [])
        let reordered = SubsonicSearchDisplaySnapshot(activeTerm: "x", input: "x", songIDs: ["b", "a"], artistIDs: [], albumIDs: [])
        let changedQuery = SubsonicSearchDisplaySnapshot(activeTerm: "x", input: "y", songIDs: ["a", "b"], artistIDs: [], albumIDs: [])
        XCTAssertEqual(first, same)
        XCTAssertNotEqual(first, reordered)
        XCTAssertNotEqual(first, changedQuery)
    }
}
