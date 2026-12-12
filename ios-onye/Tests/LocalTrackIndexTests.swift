import Foundation
import XCTest
@testable import Onye

final class LocalTrackIndexTests: XCTestCase {
    private func song(_ path: String) -> Track { Track(url: URL(fileURLWithPath: path)) }

    func testAmbiguousLocalTracksDoNotDisplaceServerItem() throws {
        let first = song("/a/shared.mp3"), second = song("/b/shared.mp3")
        let remote = Track(url: try XCTUnwrap(URL(string: "https://example.org/stream")), stableID: first.id)
        let index = LocalTrackIndex([first, second, remote])
        XCTAssertEqual(index.ambiguous, [first.id])
        XCTAssertTrue(index.available.isEmpty)
        XCTAssertNil(index.unique[first.id])
        XCTAssertEqual(index.playable([first, remote, second]).map(\.url), [remote.url])
    }

    func testStaleURLIsRejectedAndQueueOrderIsPreserved() {
        let first = song("/a/shared.mp3"), second = song("/a/music.mp3")
        let stale = song("/b/shared.mp3")
        let index = LocalTrackIndex([first, second])
        XCTAssertFalse(index.matches(stale))
        XCTAssertEqual(index.playable([second, stale, first]).map(\.id), [second.id, first.id])
    }

    func testEquivalentUnicodeNamesAreNotResolvedArbitrarily() {
        let first = song("/a/caf\u{e9}.mp3"), second = song("/b/cafe\u{301}.mp3")
        let index = LocalTrackIndex([first, second])
        XCTAssertTrue(index.ambiguous.contains(first.id))
        XCTAssertFalse(index.matches(second))
    }

    func testRestoreRejectsAmbiguousCurrentAndSkipsAmbiguousNeighbour() throws {
        let first = song("/a/shared.mp3"), second = song("/b/shared.mp3"), other = song("/a/music.mp3")
        var snapshot = PlaybackSnapshot(currentID: first.id, queueIDs: [first.id, other.id],
                                        position: 12, shuffle: false, repeatMode: 0)
        let index = LocalTrackIndex([first, second, other])
        XCTAssertNil(index.preview(snapshot))
        snapshot.currentID = other.id
        let preview = try XCTUnwrap(index.preview(snapshot))
        XCTAssertEqual(preview.queueIDs, [other.id])
        XCTAssertEqual(preview.missingCount, 1)
        XCTAssertEqual(LocalTrackIndex([first, other]).preview(snapshot)?.queueIDs, snapshot.queueIDs)
    }

    func testMoveKeepsAmbiguousReferenceInPlace() {
        let a = song("/a/a.mp3"), b = song("/a/b.mp3"), conflict = song("/a/conflict.mp3")
        let index = LocalTrackIndex([a, b, conflict, song("/b/conflict.mp3")])
        let moved = LibraryRules.moveVisible(ids: [a.id, conflict.id, b.id], available: index.available,
                                             source: IndexSet(integer: 0), destination: 2)
        XCTAssertEqual(moved, [b.id, conflict.id, a.id])
    }

    func testTransferConfirmationFailsAfterDuplicateAppears() throws {
        let track = song("/a/a.mp3")
        let source = LocalPlaylist(id: UUID(), name: "Source", trackIDs: [track.id])
        let target = LocalPlaylist(id: UUID(), name: "Target", trackIDs: [])
        let plan = try XCTUnwrap(PlaylistTransfer.make(source: source, target: target,
            available: LocalTrackIndex([track]).available, keepMissing: false))
        let changed = LocalTrackIndex([track, song("/b/a.mp3")])
        XCTAssertFalse(PlaylistTransfer.stillValid(plan, source: source, target: target, available: changed.available))
    }
}
