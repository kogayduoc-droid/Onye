import Foundation
import XCTest
@testable import Onye

final class QueuePlaylistPolicyTests: XCTestCase {
    func testPreservesOrderAndSkipsRemoteEvenOnIDCollision() {
        let items = [QueuePlaylistItem(id: "a.mp3", isLocal: true),
                     QueuePlaylistItem(id: "a.mp3", isLocal: false),
                     QueuePlaylistItem(id: "missing.mp3", isLocal: true),
                     QueuePlaylistItem(id: "b.mp3", isLocal: true),
                     QueuePlaylistItem(id: "a.mp3", isLocal: true)]
        let plan = QueuePlaylistPolicy.make(items: items, available: ["a.mp3", "b.mp3"])
        XCTAssertEqual(plan.ids, ["a.mp3", "b.mp3"])
        XCTAssertEqual(plan.remote, 1)
        XCTAssertEqual(plan.unavailable, 1)
        XCTAssertEqual(plan.duplicates, 1)
        XCTAssertEqual(plan.overLimit, 0)
    }

    func testLimitAndInvalidIDs() {
        let items = [QueuePlaylistItem(id: "", isLocal: true), QueuePlaylistItem(id: "x", isLocal: true),
                     QueuePlaylistItem(id: "y", isLocal: true), QueuePlaylistItem(id: "y", isLocal: true)]
        let plan = QueuePlaylistPolicy.make(items: items, available: ["", "x", "y"], limit: 1)
        XCTAssertEqual(plan.ids, ["x"])
        XCTAssertEqual(plan.unavailable, 1)
        XCTAssertEqual(plan.overLimit, 1)
        XCTAssertEqual(plan.duplicates, 1)
        XCTAssertTrue(QueuePlaylistPolicy.make(items: items, available: ["x"], limit: 0).ids.isEmpty)
    }
    func testQueueSnapshotSkipsAmbiguousAndChangedURL() {
        let original = Track(url: URL(fileURLWithPath: "/old/a.mp3"))
        let replacement = Track(url: URL(fileURLWithPath: "/new/a.mp3"))
        let good = Track(url: URL(fileURLWithPath: "/new/b.mp3"))
        let items = [original, good].map { QueuePlaylistItem(id: $0.id, isLocal: true, snapshotURL: $0.url) }
        func plan(_ index: LocalTrackIndex) -> QueuePlaylistPlan {
            QueuePlaylistPolicy.make(items: items, available: index.available, matchesSnapshot: { item in
                guard let url = item.snapshotURL else { return false }
                return index.matches(id: item.id, url: url)
            })
        }
        let first = plan(LocalTrackIndex([original, good]))
        let replaced = plan(LocalTrackIndex([replacement, good]))
        XCTAssertEqual(first.ids, [original.id, good.id])
        XCTAssertEqual(replaced.ids, [good.id])
        XCTAssertEqual(replaced.unavailable, 1)
        XCTAssertNotEqual(first, replaced)
        XCTAssertEqual(plan(LocalTrackIndex([original, replacement, good])).ids, [good.id])
    }

}

final class CollectionSnapshotPolicyTests: XCTestCase {
    func testSnapshotRevalidatesAvailabilityAndKeepsCapturedOrder() {
        let captured = [QueuePlaylistItem(id: "b", isLocal: true), QueuePlaylistItem(id: "a", isLocal: true), QueuePlaylistItem(id: "c", isLocal: true)]
        let before = QueuePlaylistPolicy.make(items: captured, available: ["a", "b", "c"])
        XCTAssertEqual(before.ids, ["b", "a", "c"])
        let after = QueuePlaylistPolicy.make(items: captured, available: ["a", "c"])
        XCTAssertEqual(after.ids, ["a", "c"])
        XCTAssertEqual(after.unavailable, 1)
    }
    func testSnapshotRejectsChangedURLAmbiguousIDAndMissingURL() {
        let old = Track(url: URL(fileURLWithPath: "/old/a.mp3"))
        let replacement = Track(url: URL(fileURLWithPath: "/new/a.mp3"))
        let intact = Track(url: URL(fileURLWithPath: "/new/b.mp3"))
        let index = LocalTrackIndex([replacement, intact])
        let captured = [QueuePlaylistItem(id: old.id, isLocal: true, snapshotURL: old.url),
                        QueuePlaylistItem(id: intact.id, isLocal: true, snapshotURL: intact.url),
                        QueuePlaylistItem(id: intact.id, isLocal: true)]
        func plan(_ index: LocalTrackIndex) -> QueuePlaylistPlan {
            QueuePlaylistPolicy.make(items: captured, available: index.available, matchesSnapshot: { item in
                guard let url = item.snapshotURL else { return false }
                return index.matches(id: item.id, url: url)
            })
        }
        let changed = plan(index)
        XCTAssertEqual(changed.ids, [intact.id])
        XCTAssertEqual(changed.unavailable, 2)
        let ambiguous = plan(LocalTrackIndex([old, replacement, intact]))
        XCTAssertEqual(ambiguous.ids, [intact.id])
        XCTAssertEqual(ambiguous.unavailable, 2)
    }

    func testConfirmationDetectsChangedOrderMembershipAndCounts() {
        let original = QueuePlaylistPlan(ids: ["a", "b"], remote: 1, unavailable: 2, duplicates: 3, overLimit: 4)
        XCTAssertEqual(original, QueuePlaylistPlan(ids: ["a", "b"], remote: 1, unavailable: 2, duplicates: 3, overLimit: 4))
        XCTAssertNotEqual(original, QueuePlaylistPlan(ids: ["b", "a"], remote: 1, unavailable: 2, duplicates: 3, overLimit: 4))
        XCTAssertNotEqual(original, QueuePlaylistPlan(ids: ["a", "c"], remote: 1, unavailable: 2, duplicates: 3, overLimit: 4))
        XCTAssertNotEqual(original, QueuePlaylistPlan(ids: ["a", "b"], remote: 2, unavailable: 2, duplicates: 3, overLimit: 4))
        XCTAssertNotEqual(original, QueuePlaylistPlan(ids: ["a", "b"], remote: 1, unavailable: 3, duplicates: 3, overLimit: 4))
        XCTAssertNotEqual(original, QueuePlaylistPlan(ids: ["a", "b"], remote: 1, unavailable: 2, duplicates: 4, overLimit: 4))
        XCTAssertNotEqual(original, QueuePlaylistPlan(ids: ["a", "b"], remote: 1, unavailable: 2, duplicates: 3, overLimit: 5))
    }

}
