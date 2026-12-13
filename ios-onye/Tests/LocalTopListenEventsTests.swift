import Foundation
import XCTest
@testable import Onye

final class LocalTopListenEventsTests: XCTestCase {
    private func event(_ name: String, _ time: Double) -> LocalListenEvent {
        LocalListenEvent(id: UUID(), filename: name, timestamp: time)
    }
    func testRanksByCountAndDeterministicNameOnTie() throws {
        let events = [event("b.mp3", 100), event("a.mp3", 200), event("b.mp3", 200), event("c.mp3", 100)]
        let result = try XCTUnwrap(LocalTopListenEvents.rank(events, period: .all, now: 200, available: ["a.mp3", "b.mp3", "c.mp3"]))
        XCTAssertEqual(result.rows, [LocalTopListenRow(id: "b.mp3", count: 2), LocalTopListenRow(id: "a.mp3", count: 1), LocalTopListenRow(id: "c.mp3", count: 1)])
    }
    func testWindowHasExclusiveStartAndIncludesNow() throws {
        let now = 100_000.0
        let events = [event("start", now - 86_400), event("inside", now - 86_399), event("now", now), event("future", now + 1)]
        let result = try XCTUnwrap(LocalTopListenEvents.rank(events, period: .day, now: now, available: ["start", "inside", "now", "future"]))
        XCTAssertEqual(Set(result.rows.map(\.id)), ["inside", "now"])
        XCTAssertEqual(result.futureEvents, 1)
    }
    func testUnavailableDoesNotBecomePlayableAndFutureExcludedForAll() throws {
        let events = [event("ambiguous", 1), event("missing", 2), event("good", 3), event("future", 5)]
        let result = try XCTUnwrap(LocalTopListenEvents.rank(events, period: .all, now: 4, available: ["good"]))
        XCTAssertEqual(result.rows, [LocalTopListenRow(id: "good", count: 1)])
        XCTAssertEqual(result.skippedEvents, 2)
        XCTAssertEqual(result.futureEvents, 1)
    }
    func testLimitAndEmptyHistory() throws {
        let events = (0..<105).map { event("\($0).mp3", 100) }
        let available = Set(events.map(\.filename))
        let result = try XCTUnwrap(LocalTopListenEvents.rank(events, period: .week, now: 100, available: available))
        XCTAssertEqual(result.rows.count, 100)
        XCTAssertEqual(result.hiddenSongs, 5)
        XCTAssertTrue(try XCTUnwrap(LocalTopListenEvents.rank([], period: .all, now: 100, available: [])).rows.isEmpty)
    }
    func testRejectsInvalidInput() {
        let one = event("a", 1)
        XCTAssertNil(LocalTopListenEvents.rank([one, one], period: .all, now: 10, available: ["a"]))
        XCTAssertNil(LocalTopListenEvents.rank([], period: .all, now: .nan, available: []))
    }
    func testDurationRankingUsesOnlyMeasuredEventsAndNeverInventsOldTimes() throws {
        let a = LocalListenEvent(id: UUID(), filename: "a.mp3", timestamp: 10, listenedSeconds: 70)
        let b = LocalListenEvent(id: UUID(), filename: "b.mp3", timestamp: 20, listenedSeconds: 90)
        let anotherA = LocalListenEvent(id: UUID(), filename: "a.mp3", timestamp: 30, listenedSeconds: 25)
        let oldA = event("a.mp3", 40), oldC = event("c.mp3", 50)
        let result = try XCTUnwrap(LocalTopListenEvents.rank([a, b, anotherA, oldA, oldC], period: .all, now: 50,
            available: ["a.mp3", "b.mp3", "c.mp3"], metric: .time))
        XCTAssertEqual(result.rows.map(\.id), ["a.mp3", "b.mp3"])
        XCTAssertEqual(result.rows.first?.measuredSeconds, 95)
        XCTAssertEqual(result.rows.first?.count, 3)
        XCTAssertEqual(result.rows.first?.measuredEvents, 2)
        XCTAssertEqual(result.unknownDurationEvents, 2)
        let byPlays = try XCTUnwrap(LocalTopListenEvents.rank([oldC], period: .all, now: 50, available: ["c.mp3"]))
        XCTAssertEqual(byPlays.rows.map(\.id), ["c.mp3"])
        XCTAssertTrue(try XCTUnwrap(LocalTopListenEvents.rank([oldC], period: .all, now: 50, available: ["c.mp3"], metric: .time)).rows.isEmpty)
    }

    func testMeasuredTotalsExcludeFutureAndMissingDurationsWithoutTopLimit() throws {
        let timed = (0..<105).map { LocalListenEvent(id: UUID(), filename: "\($0).mp3", timestamp: 10, listenedSeconds: 2) }
        let more = LocalListenEvent(id: UUID(), filename: "0.mp3", timestamp: 20, listenedSeconds: 3)
        let old = event("old.mp3", 20)
        let future = LocalListenEvent(id: UUID(), filename: "0.mp3", timestamp: 21, listenedSeconds: 100)
        let result = try XCTUnwrap(LocalTopListenEvents.measuredTotals(timed + [more, old, future], now: 20))
        XCTAssertEqual(result.count, 105)
        XCTAssertEqual(result["0.mp3"], 5)
        XCTAssertNil(result["old.mp3"])
        XCTAssertNil(LocalTopListenEvents.measuredTotals([more, more], now: 20))
        XCTAssertNil(LocalTopListenEvents.measuredTotals([], now: .nan))
    }

}
