import XCTest
@testable import Onye

final class PlaylistPolicyTests: XCTestCase {
    func testNameValidationAndLimit() {
        XCTAssertNil(PlaylistPolicy.name(" \n "))
        XCTAssertEqual(PlaylistPolicy.name("  Mix  "), "Mix")
        XCTAssertEqual(PlaylistPolicy.name(String(repeating: "a", count: 301))?.count, 300)
    }
    func testOnlyValidLocalIDsWithinLimitCanBeAdded() {
        XCTAssertTrue(PlaylistPolicy.canAdd(trackID: "song.mp3", isLocal: true, count: 49_999))
        XCTAssertFalse(PlaylistPolicy.canAdd(trackID: "song.mp3", isLocal: true, count: 50_000))
        XCTAssertFalse(PlaylistPolicy.canAdd(trackID: "subsonic:123", isLocal: false, count: 0))
        XCTAssertFalse(PlaylistPolicy.canAdd(trackID: "", isLocal: true, count: 0))
        XCTAssertFalse(PlaylistPolicy.canAdd(trackID: String(repeating: "x", count: 2001), isLocal: true, count: 0))
    }
    func testBatchPlanPreservesOrderAndReportsFailures() {
        let plan = PlaylistPolicy.planAdd(existing: ["a"], candidates: ["b", "a", "b", "missing", "c", "d"], available: ["a", "b", "c", "d"], limit: 3)
        XCTAssertEqual(plan.appended, ["b", "c"])
        XCTAssertEqual(plan.duplicateCount, 2)
        XCTAssertEqual(plan.unavailableCount, 1)
        XCTAssertEqual(plan.overLimitCount, 1)
    }
    func testBatchDoesNotExceedLimit() {
        let plan = PlaylistPolicy.planAdd(existing: ["a"], candidates: ["b"], available: ["b"], limit: 1)
        XCTAssertTrue(plan.appended.isEmpty)
        XCTAssertEqual(plan.overLimitCount, 1)
    }
    func testCopyNamePreservesSuffixAndLength() {
        XCTAssertEqual(PlaylistPolicy.copyName(" Mix "), "Mix (bản sao)")
        let long = PlaylistPolicy.copyName(String(repeating: "🎵", count: 400))
        XCTAssertEqual(long.count, PlaylistPolicy.maximumNameCharacters)
        XCTAssertTrue(long.hasSuffix(" (bản sao)"))
        XCTAssertEqual(PlaylistPolicy.copyName("  "), "Playlist (bản sao)")
    }
    func testBulkRemoveKeepsOrderAndReportsMissingAndDuplicates() {
        let plan = PlaylistPolicy.planRemove(existing: ["a", "missing", "b", "c"], candidates: ["missing", "b", "b", "absent"])
        XCTAssertEqual(plan.result, ["a", "c"])
        XCTAssertEqual(plan.removed, 2)
        XCTAssertEqual(plan.skipped, 2)
        XCTAssertEqual(plan.overLimit, 0)
    }
    func testBulkRemoveMaximum() {
        let ids = (0..<1_001).map { "song-\($0)" }
        let plan = PlaylistPolicy.planRemove(existing: ids, candidates: ids)
        XCTAssertEqual(plan.removed, 1_000)
        XCTAssertEqual(plan.overLimit, 1)
        XCTAssertEqual(plan.result, ["song-1000"])
    }
    func testRemovalUndoRestoresOrderAndRejectsConflicts() {
        let undo = PlaylistRemovalUndo(playlistID: UUID(), before: ["a", "missing", "b"], expected: ["a", "b"])
        XCTAssertEqual(undo.restoredIDs(current: ["a", "b"]), ["a", "missing", "b"])
        XCTAssertNil(undo.restoredIDs(current: ["b", "a"]))
        XCTAssertNil(undo.restoredIDs(current: ["a", "b", "c"]))
        XCTAssertNil(undo.restoredIDs(current: ["a"]))
    }
    func testRemovalUndoRejectsOversizeSnapshot() {
        let undo = PlaylistRemovalUndo(playlistID: UUID(), before: Array(repeating: "a", count: PlaylistPolicy.maximumTracks + 1), expected: [])
        XCTAssertNil(undo.restoredIDs(current: []))
    }
    func testPlaylistSearchFieldsAndAccentNormalization() {
        let fields = ("Bài hát", "Đà Nẵng", "Mùa hè", "track-42.mp3")
        func matches(_ query: String) -> Bool {
            PlaylistPolicy.matchesSearch(needle: LibrarySearch.normalized(query), title: fields.0,
                                         artist: fields.1, album: fields.2, filename: fields.3)
        }
        XCTAssertTrue(matches("bai hat"))
        XCTAssertTrue(matches("da nang"))
        XCTAssertTrue(matches("mua he"))
        XCTAssertTrue(matches("TRACK-42"))
        XCTAssertTrue(matches("  "))
        XCTAssertFalse(matches("không có"))
    }
    func testInvalidatedUndoDoesNotRestoreEvenIfListMatchesAgain() {
        let undo = PlaylistRemovalUndo(playlistID: UUID(), before: ["a", "b"], expected: ["a"], invalidated: true)
        XCTAssertNil(undo.restoredIDs(current: ["a"]))
    }
    func testSortPlaylistPreservesMissingSlotsAndUsesEffectiveKeys() throws {
        let a = LibrarySortKey(id: "a", filename: "a", title: "Z", artist: "Singer", album: nil, playCount: 3)
        let b = LibrarySortKey(id: "b", filename: "b", title: "A", artist: "Singer", album: nil, playCount: 1)
        let keys = ["a": a, "b": b]
        XCTAssertEqual(PlaylistPolicy.sortedIDs(["a", "missing", "b"], keys: keys, order: .title), ["b", "missing", "a"])
        XCTAssertEqual(PlaylistPolicy.sortedIDs(["b", "missing", "a"], keys: keys, order: .mostPlayed), ["a", "missing", "b"])
        XCTAssertEqual(PlaylistPolicy.sortedIDs(["missing"], keys: keys, order: .title), ["missing"])
    }
    func testSortPlaylistRejectsDuplicateOrInconsistentIDs() {
        let key = LibrarySortKey(id: "wrong", filename: "a", title: "A", artist: nil, album: nil)
        XCTAssertNil(PlaylistPolicy.sortedIDs(["a", "a"], keys: [:], order: .title))
        XCTAssertNil(PlaylistPolicy.sortedIDs(["a"], keys: ["a": key], order: .title))
        XCTAssertNil(PlaylistPolicy.sortedIDs(Array(repeating: "a", count: PlaylistPolicy.maximumTracks + 1), keys: [:], order: .title))
    }
    func testAddManyHonorsProcessingLimit() {
        let ids = (0..<1_001).map { "song-\($0)" }
        let plan = PlaylistPolicy.planAdd(existing: [], candidates: ids, available: Set(ids))
        XCTAssertEqual(plan.appended.count, 1_000)
        XCTAssertEqual(plan.overLimitCount, 1)
        XCTAssertEqual(plan.appended.first, "song-0")
        XCTAssertEqual(plan.appended.last, "song-999")
    }
    func testBatchAddUndoRejectsSubsequentChangesAndPreservesMissingItems() {
        let undo = PlaylistRemovalUndo(playlistID: UUID(), before: ["old", "missing"], expected: ["old", "missing", "new"])
        XCTAssertEqual(undo.restoredIDs(current: ["old", "missing", "new"]), ["old", "missing"])
        XCTAssertNil(undo.restoredIDs(current: ["old", "new", "missing"]))
        let invalidated = PlaylistRemovalUndo(playlistID: UUID(), before: ["old"], expected: ["old", "new"], invalidated: true)
        XCTAssertNil(invalidated.restoredIDs(current: ["old", "new"]))
    }
    func testReviewedRemovalPreservesOrderAndRejectsChanges() throws {
        let id = UUID()
        let review = try XCTUnwrap(PlaylistReviewedRemoval.make(playlistID: id, before: ["a", "missing", "b", "c"], selected: ["c", "missing"]))
        XCTAssertEqual(review.result, ["a", "b"])
        XCTAssertTrue(review.isValid(playlistID: id, current: ["a", "missing", "b", "c"]))
        XCTAssertFalse(review.isValid(playlistID: id, current: ["missing", "a", "b", "c"]))
        XCTAssertFalse(review.isValid(playlistID: id, current: ["a", "missing", "b", "d"]))
        XCTAssertFalse(review.isValid(playlistID: UUID(), current: ["a", "missing", "b", "c"]))
    }
    func testReviewedRemovalRejectsInvalidSelectionAndSnapshot() {
        let id = UUID()
        XCTAssertNil(PlaylistReviewedRemoval.make(playlistID: id, before: ["a"], selected: []))
        XCTAssertNil(PlaylistReviewedRemoval.make(playlistID: id, before: ["a"], selected: ["absent"]))
        XCTAssertNil(PlaylistReviewedRemoval.make(playlistID: id, before: ["a", "a"], selected: ["a"]))
        XCTAssertNil(PlaylistReviewedRemoval.make(playlistID: id, before: [""], selected: [""]))
        let ids = (0...PlaylistPolicy.maximumRemovalBatch).map { "\($0)" }
        XCTAssertNil(PlaylistReviewedRemoval.make(playlistID: id, before: ids, selected: Set(ids)))
    }
    func testReviewedRemovalRejectsForgedResult() throws {
        let id = UUID()
        let forged = PlaylistReviewedRemoval(playlistID: id, before: ["a", "b"], selected: ["a"], result: [])
        XCTAssertFalse(forged.isValid(playlistID: id, current: ["a", "b"]))
    }

}
