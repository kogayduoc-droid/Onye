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
}
