import XCTest
@testable import Onye

final class PlaylistDeletionReviewTests: XCTestCase {
    func testRemovalPreservesUnselectedOrderAndAllowsUnrelatedChanges() throws {
        let a = LocalPlaylist(id: UUID(), name: "A", trackIDs: ["one", "missing"])
        let b = LocalPlaylist(id: UUID(), name: "B", trackIDs: ["two"])
        let c = LocalPlaylist(id: UUID(), name: "C", trackIDs: [])
        let review = try XCTUnwrap(PlaylistDeletionReview.make(selected: [b], current: [a, b]))
        XCTAssertEqual(try XCTUnwrap(review.remaining(current: [c, a, b])).map(\.id), [c.id, a.id])
        XCTAssertEqual(review.targets.first?.trackIDs, ["two"])
    }

    func testRejectsSelectedPlaylistChangesOrDisappearance() throws {
        let original = LocalPlaylist(id: UUID(), name: "A", trackIDs: ["one", "two"], coverStyle: "gradient")
        let review = try XCTUnwrap(PlaylistDeletionReview.make(selected: [original], current: [original]))
        var changed = original; changed.trackIDs.reverse()
        XCTAssertNil(review.remaining(current: [changed]))
        changed = original; changed.name = "B"
        XCTAssertNil(review.remaining(current: [changed]))
        changed = original; changed.coverStyle = "photo"
        XCTAssertNil(review.remaining(current: [changed]))
        XCTAssertNil(review.remaining(current: []))
    }

    func testRejectsInvalidTargetsAndAmbiguousPlaylistIDs() {
        let a = LocalPlaylist(id: UUID(), name: "A", trackIDs: [])
        let other = LocalPlaylist(id: UUID(), name: "Other", trackIDs: [])
        XCTAssertNil(PlaylistDeletionReview.make(selected: [], current: [a]))
        XCTAssertNil(PlaylistDeletionReview.make(selected: [a, a], current: [a]))
        XCTAssertNil(PlaylistDeletionReview.make(selected: [a], current: [a, a]))
        XCTAssertNil(PlaylistDeletionReview.make(selected: [a], current: [other]))
        let oversized = (0...PlaylistPolicy.maximumPlaylists).map { _ in LocalPlaylist(id: UUID(), name: "X", trackIDs: []) }
        XCTAssertNil(PlaylistDeletionReview.make(selected: [a], current: oversized))
    }

    func testMultipleTargetsAreAllValidatedBeforeRemoval() throws {
        let a = LocalPlaylist(id: UUID(), name: "A", trackIDs: ["one"])
        let b = LocalPlaylist(id: UUID(), name: "B", trackIDs: ["two"])
        let review = try XCTUnwrap(PlaylistDeletionReview.make(selected: [a, b], current: [a, b]))
        XCTAssertEqual(try XCTUnwrap(review.remaining(current: [a, b])).count, 0)
        var changed = b; changed.trackIDs.append("three")
        XCTAssertNil(review.remaining(current: [a, changed]))
    }
}
