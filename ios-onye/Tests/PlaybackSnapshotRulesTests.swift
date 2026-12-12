import XCTest
@testable import Onye

final class PlaybackSnapshotRulesTests: XCTestCase {
    func testRestoreDropsMissingDuplicatesAndKeepsOrder() {
        let ids = PlaybackSnapshotRules.queue(["a", "missing", "a", "b"], current: "b", available: ["a", "b"])
        XCTAssertEqual(ids, ["a", "b"])
    }
    func testCurrentIsAlwaysKeptWhenQueueIsTruncated() {
        let ids = PlaybackSnapshotRules.queue(["a", "b", "c"], current: "c", available: ["a", "b", "c"], limit: 2)
        XCTAssertEqual(ids, ["c", "a"])
        XCTAssertEqual(PlaybackSnapshotRules.queue(["a"], current: "missing", available: ["a"]), [])
    }
    func testPositionIsFiniteAndBounded() {
        XCTAssertEqual(PlaybackSnapshotRules.position(.nan), 0)
        XCTAssertEqual(PlaybackSnapshotRules.position(-10), 0)
        XCTAssertEqual(PlaybackSnapshotRules.position(10), 10)
        XCTAssertEqual(PlaybackSnapshotRules.position(Double.greatestFiniteMagnitude), PlaybackSnapshotRules.maximumPosition)
    }
    func testPreviewReportsInvalidAndMissingWithoutChangingSource() throws {
        let snapshot = PlaybackSnapshot(currentID: "a", queueIDs: ["b", "missing", "b", "a"], position: -5, shuffle: true, repeatMode: 99)
        let preview = try XCTUnwrap(PlaybackSnapshotRules.preview(snapshot, available: ["a", "b"]))
        XCTAssertEqual(preview.queueIDs, ["b", "a"])
        XCTAssertEqual(preview.missingCount, 1)
        XCTAssertEqual(preview.duplicateCount, 1)
        XCTAssertEqual(preview.position, 0)
        XCTAssertEqual(preview.repeatMode, 2)
        XCTAssertNil(PlaybackSnapshotRules.preview(snapshot, available: ["b"]))
        XCTAssertEqual(snapshot.queueIDs.count, 4)
    }
    func testPreviewProtectsCurrentWhenQueueIsOversize() throws {
        let ids = (0..<50_001).map { "\($0)" }
        let snapshot = PlaybackSnapshot(currentID: "50000", queueIDs: ids, position: 3, shuffle: false, repeatMode: 0)
        let preview = try XCTUnwrap(PlaybackSnapshotRules.preview(snapshot, available: Set(ids)))
        XCTAssertEqual(preview.queueIDs.count, 50_000)
        XCTAssertEqual(preview.queueIDs.first, "50000")
        XCTAssertEqual(preview.droppedForLimit, 1)
    }
}
