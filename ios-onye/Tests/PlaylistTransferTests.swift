import Foundation
import XCTest
@testable import Onye

final class PlaylistTransferTests: XCTestCase {
    private func list(_ ids: [String]) -> LocalPlaylist { LocalPlaylist(id: UUID(), name: "List", trackIDs: ids) }
    func testPreviewSkipsDuplicatesAndOptionallyKeepsMissing() throws {
        let source = list(["a", "b", "c", "d"]), target = list(["b", "z"])
        let available: Set<String> = ["a", "b", "d"]
        let skip = try XCTUnwrap(PlaylistTransfer.make(source: source, target: target, available: available, keepMissing: false))
        XCTAssertEqual(skip.appended, ["a", "d"])
        XCTAssertEqual(skip.duplicateCount, 1)
        XCTAssertEqual(skip.missingSkipped, 1)
        XCTAssertEqual(skip.missingIncluded, 0)
        let keep = try XCTUnwrap(PlaylistTransfer.make(source: source, target: target, available: available, keepMissing: true))
        XCTAssertEqual(keep.appended, ["a", "c", "d"])
        XCTAssertEqual(keep.missingIncluded, 1)
        XCTAssertEqual(target.trackIDs, ["b", "z"])
    }
    func testBatchIndexAllowsRemainingSongsWithoutChangingOrder() throws {
        let ids = (0..<1004).map { "\($0).mp3" }
        let source = list(ids), target = list([])
        let plan = try XCTUnwrap(PlaylistTransfer.make(source: source, target: target, available: Set(ids), keepMissing: false, batchIndex: 1))
        XCTAssertEqual(plan.appended, Array(ids.suffix(4)))
        XCTAssertEqual(plan.beyondBatch, 1000)
        XCTAssertNil(PlaylistTransfer.make(source: source, target: target, available: Set(ids), keepMissing: false, batchIndex: 2))
        XCTAssertNil(PlaylistTransfer.make(source: source, target: target, available: Set(ids), keepMissing: false, batchIndex: -1))
    }
    func testRejectsChangedSourceTargetAndAvailability() throws {
        let source = list(["a", "b"]), target = list(["x"])
        let plan = try XCTUnwrap(PlaylistTransfer.make(source: source, target: target, available: ["a", "b"], keepMissing: true))
        XCTAssertTrue(PlaylistTransfer.stillValid(plan, source: source, target: target, available: ["a", "b", "unrelated"]))
        var changedSource = source; changedSource.trackIDs.reverse()
        var changedTarget = target; changedTarget.trackIDs.append("a")
        XCTAssertFalse(PlaylistTransfer.stillValid(plan, source: changedSource, target: target, available: ["a", "b"]))
        XCTAssertFalse(PlaylistTransfer.stillValid(plan, source: source, target: changedTarget, available: ["a", "b"]))
        XCTAssertFalse(PlaylistTransfer.stillValid(plan, source: source, target: target, available: ["a"]))
        XCTAssertNil(PlaylistTransfer.make(source: source, target: source, available: [], keepMissing: true))
    }
    func testManualSelectionPreservesSourceOrderAndAccountsForHiddenMissing() throws {
        let source = list(["a", "b", "c", "d"]), target = list(["d"])
        let plan = try XCTUnwrap(PlaylistTransfer.make(source: source, target: target, available: ["a", "b", "d"],
                                                         keepMissing: true, selectedIDs: ["d", "c", "a"]))
        XCTAssertEqual(plan.appended, ["a", "c"])
        XCTAssertEqual(plan.duplicateCount, 1)
        XCTAssertEqual(plan.missingIncluded, 1)
        XCTAssertEqual(plan.notSelected, 1)
        XCTAssertTrue(PlaylistTransfer.stillValid(plan, source: source, target: target, available: ["a", "b", "d"]))
        XCTAssertFalse(PlaylistTransfer.stillValid(plan, source: source, target: target, available: ["a", "b", "c", "d"]))
    }
    func testManualSelectionRejectsEmptyOrOutsideSelectedBatch() {
        let ids = (0..<1002).map { "\($0)" }
        let source = list(ids), target = list([])
        XCTAssertNil(PlaylistTransfer.make(source: source, target: target, available: Set(ids), keepMissing: true, selectedIDs: []))
        XCTAssertNil(PlaylistTransfer.make(source: source, target: target, available: Set(ids), keepMissing: true, selectedIDs: ["1000"]))
        XCTAssertNotNil(PlaylistTransfer.make(source: source, target: target, available: Set(ids), keepMissing: true, batchIndex: 1, selectedIDs: ["1000"]))
    }
    func testCapacityAndInvalidInputs() throws {
        let source = list(["a", "b"])
        let target = list((0..<(PlaylistPolicy.maximumTracks - 1)).map { "existing-\($0)" })
        let plan = try XCTUnwrap(PlaylistTransfer.make(source: source, target: target, available: ["a", "b"], keepMissing: false))
        XCTAssertEqual(plan.appended, ["a"])
        XCTAssertEqual(plan.beyondCapacity, 1)
        XCTAssertNil(PlaylistTransfer.make(source: list(["x", "x"]), target: target, available: [], keepMissing: true))
    }
}
