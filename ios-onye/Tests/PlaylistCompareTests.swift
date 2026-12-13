import XCTest
@testable import Onye

final class PlaylistCompareTests: XCTestCase {
    let a = LocalPlaylist(id: UUID(), name: "A", trackIDs: ["a", "shared", "missing"])
    let b = LocalPlaylist(id: UUID(), name: "B", trackIDs: ["b", "shared", "missing"])
    let available: Set<String> = ["a", "shared", "b"]

    func testOperationsPreserveDefinedOrder() throws {
        func result(_ op: PlaylistCompareOperation) throws -> PlaylistComparePlan {
            try XCTUnwrap(PlaylistCompare.make(a: a, b: b, operation: op, keepMissing: true, available: available))
        }
        let union = try result(.union)
        XCTAssertEqual(union.result, ["a", "shared", "missing", "b"])
        XCTAssertEqual(union.common, 2)
        XCTAssertEqual(union.onlyA, 1)
        XCTAssertEqual(union.onlyB, 1)
        XCTAssertEqual(union.missing, 1)
        XCTAssertEqual(try result(.intersection).result, ["shared", "missing"])
        XCTAssertEqual(try result(.onlyA).result, ["a"])
        XCTAssertEqual(try result(.onlyB).result, ["b"])
    }
    func testExcludeMissingAndInvalidateStaleSnapshot() throws {
        let p = try XCTUnwrap(PlaylistCompare.make(a: a, b: b, operation: .union, keepMissing: false, available: available))
        XCTAssertEqual(p.result, ["a", "shared", "b"])
        XCTAssertEqual(p.excludedMissing, 1)
        XCTAssertTrue(PlaylistCompare.stillValid(p, a: a, b: b, available: available))
        XCTAssertFalse(PlaylistCompare.stillValid(p, a: a, b: b, available: available.union(["missing"])))
        var changed = a
        changed.trackIDs.reverse()
        XCTAssertFalse(PlaylistCompare.stillValid(p, a: changed, b: b, available: available))
    }
    func testRejectsSameAndMalformedSources() {
        XCTAssertNil(PlaylistCompare.make(a: a, b: a, operation: .union, keepMissing: true, available: available))
        let invalid = LocalPlaylist(id: UUID(), name: "x", trackIDs: ["a", "a"])
        XCTAssertNil(PlaylistCompare.make(a: a, b: invalid, operation: .union, keepMissing: true, available: available))
        let emptyID = LocalPlaylist(id: UUID(), name: "x", trackIDs: [""])
        XCTAssertNil(PlaylistCompare.make(a: a, b: emptyID, operation: .union, keepMissing: true, available: available))
    }
    func testUnionOverLimitRejectedNotTruncated() {
        let left = LocalPlaylist(id: UUID(), name: "a", trackIDs: (0..<30_000).map { "a\($0)" })
        let right = LocalPlaylist(id: UUID(), name: "b", trackIDs: (0..<30_000).map { "b\($0)" })
        XCTAssertNil(PlaylistCompare.make(a: left, b: right, operation: .union, keepMissing: true, available: []))
        XCTAssertNotNil(PlaylistCompare.make(a: left, b: right, operation: .intersection, keepMissing: true, available: []))
    }
    func testAmbiguousIDsAreNotTreatedAsMissingOrRetainedSilently() throws {
        for keepMissing in [true, false] {
            XCTAssertNil(PlaylistCompare.make(a: a, b: b, operation: .union, keepMissing: keepMissing,
                                              available: available.subtracting(["shared"]), ambiguous: ["shared"]))
            let before = try XCTUnwrap(PlaylistCompare.make(a: a, b: b, operation: .union,
                                                          keepMissing: keepMissing, available: available))
            XCTAssertFalse(PlaylistCompare.stillValid(before, a: a, b: b,
                                                       available: available.subtracting(["shared"]), ambiguous: ["shared"]))
        }
        XCTAssertNotNil(PlaylistCompare.make(a: a, b: b, operation: .onlyA, keepMissing: true,
                                             available: available.subtracting(["b"]), ambiguous: ["b"]))
    }

}
