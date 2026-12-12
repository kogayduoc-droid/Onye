import XCTest
@testable import Onye

final class ShuffleNavigatorTests: XCTestCase {
    func testVisitsAllBeforeStopping() {
        var nav = ShuffleNavigator()
        let queue = ["a", "b", "c", "d"]
        nav.reset(queue: queue, current: "a")
        var seen = ["a"]
        while let next = nav.next(queue: queue, current: seen.last!, repeatAll: false) {
            XCTAssertFalse(seen.contains(next))
            seen.append(next)
        }
        XCTAssertEqual(Set(seen), Set(queue))
    }
    func testPreviousThenNextReturnsSameTrack() {
        var nav = ShuffleNavigator()
        nav.reset(queue: ["a", "b"], current: "a")
        XCTAssertEqual(nav.next(queue: ["a", "b"], current: "a", repeatAll: false), "b")
        XCTAssertEqual(nav.previous(current: "b", queue: ["a", "b"]), "a")
        XCTAssertEqual(nav.next(queue: ["a", "b"], current: "a", repeatAll: false), "b")
    }
    func testSingleTrackAndRepeat() {
        var nav = ShuffleNavigator()
        nav.reset(queue: ["a"], current: "a")
        XCTAssertNil(nav.next(queue: ["a"], current: "a", repeatAll: false))
        XCTAssertEqual(nav.next(queue: ["a"], current: "a", repeatAll: true), "a")
    }
    func testQueueEditsDoNotPlayRemovedTracks() {
        var nav = ShuffleNavigator()
        nav.reset(queue: ["a", "b", "c"], current: "a")
        XCTAssertEqual(nav.next(queue: ["a", "c"], current: "a", repeatAll: false), "c")
    }
    func testRepeatHistoryIsBoundedAndPreviousWorks() {
        var nav = ShuffleNavigator()
        let queue = ["a", "b"]
        nav.reset(queue: queue, current: "a")
        var current = "a"
        for _ in 0..<(ShuffleNavigator.maximumHistory + 20) {
            current = nav.next(queue: queue, current: current, repeatAll: true)!
        }
        XCTAssertEqual(nav.history.count, ShuffleNavigator.maximumHistory)
        let previous = nav.previous(current: current, queue: queue)
        XCTAssertNotNil(previous)
        XCTAssertEqual(nav.next(queue: queue, current: previous!, repeatAll: true), current)
    }
    func testPrioritizedNewAndPreviouslyPlayedTracks() {
        var nav = ShuffleNavigator()
        nav.reset(queue: ["a", "b"], current: "a")
        XCTAssertEqual(nav.next(queue: ["a", "b"], current: "a", repeatAll: false), "b")
        let expanded = ["a", "b", "c"]
        nav.prioritize("a", queue: expanded, current: "b")
        XCTAssertEqual(nav.next(queue: expanded, current: "b", repeatAll: false), "a")
        nav.prioritize("c", queue: expanded, current: "a")
        XCTAssertEqual(nav.next(queue: expanded, current: "a", repeatAll: false), "c")
    }
    func testPrioritySurvivesAddingAnotherQueuedTrack() {
        var nav = ShuffleNavigator()
        nav.reset(queue: ["a", "b"], current: "a")
        nav.prioritize("b", queue: ["a", "b"], current: "a")
        XCTAssertEqual(nav.next(queue: ["a", "b", "c"], current: "a", repeatAll: false), "b")
        XCTAssertEqual(nav.next(queue: ["a", "b", "c"], current: "b", repeatAll: false), "c")
    }
    func testRemovedPriorityIsNeverPlayed() {
        var nav = ShuffleNavigator()
        nav.reset(queue: ["a", "b", "c"], current: "a")
        nav.prioritize("b", queue: ["a", "b", "c"], current: "a")
        XCTAssertEqual(nav.next(queue: ["a", "c"], current: "a", repeatAll: false), "c")
    }
    func testPreviousThenNextBeforeOtherPriority() {
        var nav = ShuffleNavigator()
        let queue = ["a", "b", "c"]
        nav.reset(queue: queue, current: "a")
        nav.prioritize("b", queue: queue, current: "a")
        nav.prioritize("c", queue: queue, current: "a")
        XCTAssertEqual(nav.next(queue: queue, current: "a", repeatAll: false), "c")
        XCTAssertEqual(nav.previous(current: "c", queue: queue), "a")
        XCTAssertEqual(nav.next(queue: queue, current: "a", repeatAll: false), "c")
        XCTAssertEqual(nav.next(queue: queue, current: "c", repeatAll: false), "b")
    }
    func testMovingPriorityToEndCancelsPriority() {
        var nav = ShuffleNavigator()
        let queue = ["a", "b", "c"]
        nav.reset(queue: queue, current: "a")
        nav.prioritize("b", queue: queue, current: "a")
        nav.enqueueLast("b", queue: queue, current: "a")
        XCTAssertEqual(nav.next(queue: queue, current: "a", repeatAll: false), "c")
        XCTAssertEqual(nav.next(queue: queue, current: "c", repeatAll: false), "b")
    }
    func testBatchPriorityAndEndRespectInputOrder() {
        var nav = ShuffleNavigator()
        let queue = ["a", "b", "c", "d"]
        nav.reset(queue: queue, current: "a")
        nav.enqueueLastMany(["c", "d"], queue: queue, current: "a")
        nav.prioritizeMany(["b"], queue: queue, current: "a")
        XCTAssertEqual(nav.next(queue: queue, current: "a", repeatAll: false), "b")
        XCTAssertEqual(nav.next(queue: queue, current: "b", repeatAll: false), "c")
        XCTAssertEqual(nav.next(queue: queue, current: "c", repeatAll: false), "d")
    }
    func testBatchPrioritizeNewQueueItemsBeforeOtherTracks() {
        var nav = ShuffleNavigator()
        nav.reset(queue: ["a", "b"], current: "a")
        let queue = ["a", "b", "c", "d"]
        nav.prioritizeMany(["d", "c"], queue: queue, current: "a")
        XCTAssertEqual(nav.next(queue: queue, current: "a", repeatAll: false), "d")
        XCTAssertEqual(nav.next(queue: queue, current: "d", repeatAll: false), "c")
        XCTAssertEqual(nav.next(queue: queue, current: "c", repeatAll: false), "b")
    }
}
