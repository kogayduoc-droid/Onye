import XCTest
@testable import Onye

final class PlaylistReviewedAddTests: XCTestCase {
    func testSelectedInLibraryOrderIncludingHiddenAndDuplicateIDs() throws {
        let playlist = LocalPlaylist(id: UUID(), name: "P", trackIDs: ["old", "b"])
        let review = try XCTUnwrap(PlaylistReviewedAdd.make(playlist: playlist,
            libraryIDs: ["c", "b", "c", "a"], selected: ["a", "c", "b"]))
        XCTAssertEqual(review.orderedSelected, ["c", "b", "a"])
        XCTAssertEqual(review.appended, ["c", "a"])
        XCTAssertEqual(review.duplicates, 1)
        XCTAssertTrue(review.isValid(playlist: playlist, libraryIDs: ["unrelated", "c", "b", "a"]))
    }

    func testRejectsChangedPlaylistSelectionAvailabilityAndOrder() throws {
        let playlist = LocalPlaylist(id: UUID(), name: "P", trackIDs: ["old"])
        let review = try XCTUnwrap(PlaylistReviewedAdd.make(playlist: playlist, libraryIDs: ["a", "b"], selected: ["a", "b"]))
        var changed = playlist; changed.trackIDs.append("another")
        XCTAssertFalse(review.isValid(playlist: changed, libraryIDs: ["a", "b"]))
        XCTAssertFalse(review.isValid(playlist: playlist, libraryIDs: ["b", "a"]))
        XCTAssertFalse(review.isValid(playlist: playlist, libraryIDs: ["a"]))
        let other = LocalPlaylist(id: UUID(), name: "P", trackIDs: ["old"])
        XCTAssertFalse(review.isValid(playlist: other, libraryIDs: ["a", "b"]))
    }

    func testRejectsInvalidInputAndOversizedSelection() {
        let playlist = LocalPlaylist(id: UUID(), name: "P", trackIDs: [])
        XCTAssertNil(PlaylistReviewedAdd.make(playlist: playlist, libraryIDs: ["a"], selected: []))
        XCTAssertNil(PlaylistReviewedAdd.make(playlist: playlist, libraryIDs: ["a"], selected: ["absent"]))
        XCTAssertNil(PlaylistReviewedAdd.make(playlist: playlist, libraryIDs: [""], selected: [""]))
        var bad = playlist; bad.trackIDs = ["dup", "dup"]
        XCTAssertNil(PlaylistReviewedAdd.make(playlist: bad, libraryIDs: ["a"], selected: ["a"]))
        let ids = (0...PlaylistPolicy.maximumAddBatch).map { "\($0)" }
        XCTAssertNil(PlaylistReviewedAdd.make(playlist: playlist, libraryIDs: ids, selected: Set(ids)))
    }

    func testCapacityAndForgedResult() throws {
        let playlist = LocalPlaylist(id: UUID(), name: "P", trackIDs: (0..<(PlaylistPolicy.maximumTracks - 1)).map { "old-\($0)" })
        let review = try XCTUnwrap(PlaylistReviewedAdd.make(playlist: playlist, libraryIDs: ["a", "b"], selected: ["a", "b"]))
        XCTAssertEqual(review.appended, ["a"])
        XCTAssertEqual(review.overLimit, 1)
        let forged = PlaylistReviewedAdd(playlistID: playlist.id, before: playlist.trackIDs, selected: ["a", "b"],
            orderedSelected: ["a", "b"], appended: ["b"], duplicates: 0, overLimit: 1)
        XCTAssertFalse(forged.isValid(playlist: playlist, libraryIDs: ["a", "b"]))
    }
}
