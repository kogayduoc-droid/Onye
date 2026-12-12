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
}
