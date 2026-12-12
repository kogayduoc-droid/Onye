import XCTest
@testable import Onye

final class RecentSearchTracksTests: XCTestCase {
    func testRecordsOnlyLocalAvailableResultFromNonemptyQuery() throws {
        let available: Set<String> = ["a.mp3", "b.mp3"]
        let first = try XCTUnwrap(RecentSearchTracks.record("a.mp3", query: "  nhạc  ", isLocal: true, available: available, in: []))
        XCTAssertEqual(first, ["a.mp3"])
        XCTAssertNil(RecentSearchTracks.record("b.mp3", query: "  \n ", isLocal: true, available: available, in: first))
        XCTAssertNil(RecentSearchTracks.record("b.mp3", query: "x", isLocal: false, available: available, in: first))
        XCTAssertNil(RecentSearchTracks.record("missing.mp3", query: "x", isLocal: true, available: available, in: first))
    }
    func testMovesExistingTrackToFrontAndCapsAtThirty() throws {
        let existing = (0..<30).map { "\($0).mp3" }
        let available = Set(existing + ["new.mp3"])
        let repeated = try XCTUnwrap(RecentSearchTracks.record("10.mp3", query: "ten", isLocal: true, available: available, in: existing))
        XCTAssertEqual(repeated.count, 30)
        XCTAssertEqual(repeated.first, "10.mp3")
        XCTAssertEqual(repeated.filter { $0 == "10.mp3" }.count, 1)
        let added = try XCTUnwrap(RecentSearchTracks.record("new.mp3", query: "ten", isLocal: true, available: available, in: existing))
        XCTAssertEqual(added.count, 30)
        XCTAssertEqual(added.first, "new.mp3")
        XCTAssertFalse(added.contains("29.mp3"))
    }
    func testClearingRequiresExactSnapshotAndRejectsCorruptState() {
        XCTAssertEqual(RecentSearchTracks.clearing(expected: ["a", "b"], current: ["a", "b"]), [])
        XCTAssertNil(RecentSearchTracks.clearing(expected: ["a", "b"], current: ["b", "a"]))
        XCTAssertNil(RecentSearchTracks.clearing(expected: ["a"], current: ["a", "a"]))
        XCTAssertNil(RecentSearchTracks.record("a", query: "x", isLocal: true, available: ["a"], in: ["a", "a"]))
    }
}
