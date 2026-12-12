import XCTest
@testable import Onye

final class PlaylistCompareDetailTests: XCTestCase {
    func testRowsIncludeExcludedAndMembership() throws {
        let a = LocalPlaylist(id: UUID(), name: "A", trackIDs: ["=missing", "shared"])
        let b = LocalPlaylist(id: UUID(), name: "B", trackIDs: ["shared", "b"])
        let plan = try XCTUnwrap(PlaylistCompare.make(a: a, b: b, operation: .union, keepMissing: false, available: ["shared", "b"]))
        let rows = PlaylistCompareDetail.rows(plan)
        XCTAssertEqual(rows.map(\.id), ["=missing", "shared", "b"])
        XCTAssertTrue(rows[0].missing)
        XCTAssertFalse(rows[0].included)
        XCTAssertTrue(rows[1].belongsA && rows[1].belongsB)
        XCTAssertFalse(rows[2].belongsA)
        XCTAssertEqual(rows.map(\.originalIndex), [1, 2, 3])
        let data = try XCTUnwrap(PlaylistCompareDetail.csv(plan: plan, rows: rows))
        XCTAssertEqual(Array(data.prefix(3)), [0xef, 0xbb, 0xbf])
        let csv = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(csv.contains("\"'=missing\""))
        XCTAssertNil(PlaylistCompareDetail.csv(plan: plan, rows: Array(rows.dropFirst())))
        XCTAssertNil(PlaylistCompareDetail.csv(plan: plan, rows: Array(rows.reversed())))
    }
    func testRecheckDetectsSwappedMissingEvenIfCountSame() throws {
        let a = LocalPlaylist(id: UUID(), name: "A", trackIDs: ["a", "b"])
        let b = LocalPlaylist(id: UUID(), name: "B", trackIDs: [])
        let plan = try XCTUnwrap(PlaylistCompare.make(a: a, b: b, operation: .union, keepMissing: true, available: ["a"]))
        XCTAssertFalse(PlaylistCompare.stillValid(plan, a: a, b: b, available: ["b"]))
    }
}
