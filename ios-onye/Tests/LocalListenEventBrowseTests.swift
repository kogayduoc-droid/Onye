import Foundation
import XCTest
@testable import Onye

final class LocalListenEventBrowseTests: XCTestCase {
    private func calendar(_ zone: String = "UTC") -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: zone)!
        return cal
    }
    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }
    private func event(_ name: String, _ date: Date) -> LocalListenEvent {
        LocalListenEvent(id: UUID(), filename: name, timestamp: date.timeIntervalSince1970)
    }
    func testGroupsDescendingAndPreservesRepeatedTracks() throws {
        let cal = calendar()
        let old = event("a.mp3", date(2025, 5, 1, calendar: cal))
        let first = event("a.mp3", date(2025, 5, 2, 1, calendar: cal))
        let second = event("a.mp3", date(2025, 5, 2, 2, calendar: cal))
        let groups = try XCTUnwrap(LocalListenEventBrowse.groups([old, first, second], range: .all, now: date(2025, 5, 2, calendar: cal), calendar: cal))
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(groups[0].events, [second, first])
        XCTAssertEqual(groups[1].events, [old])
    }
    func testSevenDayRangeIncludesTodayAndSixPreviousExcludesFuture() throws {
        let cal = calendar()
        let now = date(2025, 5, 10, calendar: cal)
        let events = [event("future", date(2025, 5, 11, calendar: cal)), event("today", now),
                      event("edge", date(2025, 5, 4, 0, calendar: cal)), event("old", date(2025, 5, 3, calendar: cal))]
        let groups = try XCTUnwrap(LocalListenEventBrowse.groups(events, range: .sevenDays, now: now, calendar: cal))
        XCTAssertEqual(groups.flatMap(\.events).map(\.filename), ["today", "edge"])
        XCTAssertEqual(try XCTUnwrap(LocalListenEventBrowse.groups(events, range: .today, now: now, calendar: cal)).flatMap(\.events).map(\.filename), ["today"])
        XCTAssertEqual(try XCTUnwrap(LocalListenEventBrowse.groups(events, range: .all, now: now, calendar: cal)).flatMap(\.events).count, 4)
    }
    func testCalendarDaysHandleDSTAndMonthBoundaries() throws {
        let cal = calendar("America/New_York")
        let now = date(2025, 3, 10, calendar: cal)
        let events = [event("edge", date(2025, 3, 4, 0, calendar: cal)), event("old", date(2025, 3, 3, calendar: cal)), event("dst", date(2025, 3, 9, 3, calendar: cal))]
        let seven = try XCTUnwrap(LocalListenEventBrowse.groups(events, range: .sevenDays, now: now, calendar: cal))
        XCTAssertEqual(seven.flatMap(\.events).map(\.filename), ["dst", "edge"])
        XCTAssertEqual(try XCTUnwrap(LocalListenEventBrowse.groups(events, range: .thirtyDays, now: now, calendar: cal)).flatMap(\.events).count, 3)
    }
    func testTimezoneChangesDayGrouping() throws {
        let utc = calendar(), local = calendar("Asia/Ho_Chi_Minh")
        let events = [event("one", date(2025, 5, 1, 20, calendar: utc)), event("two", date(2025, 5, 2, 1, calendar: utc))]
        let now = date(2025, 5, 3, calendar: utc)
        XCTAssertEqual(try XCTUnwrap(LocalListenEventBrowse.groups(events, range: .all, now: now, calendar: utc)).count, 2)
        XCTAssertEqual(try XCTUnwrap(LocalListenEventBrowse.groups(events, range: .all, now: now, calendar: local)).count, 1)
    }
    func testRejectsInvalidDateOrDuplicateEvents() {
        let cal = calendar(), one = event("a", date(2025, 1, 1, calendar: cal))
        XCTAssertNil(LocalListenEventBrowse.groups([one, one], range: .all, now: Date(), calendar: cal))
        XCTAssertNil(LocalListenEventBrowse.groups([one], range: .all, now: Date(timeIntervalSince1970: .nan), calendar: cal))
    }
    func testCSVContainsOnlyFilenamesAndUTCWithFormulaProtection() throws {
        let item = event("=x,\"song\".mp3", Date(timeIntervalSince1970: 0))
        let data = try XCTUnwrap(LocalListenEventCSV.encode([item]))
        XCTAssertEqual(Array(data.prefix(3)), [0xef, 0xbb, 0xbf])
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(text.contains("\"'=x,\"\"song\"\".mp3\",\"1970-01-01T00:00:00.000Z\""))
        XCTAssertFalse(text.contains(item.id.uuidString))
        XCTAssertNil(LocalListenEventCSV.encode([item, item]))
    }
    func testCSVRejectsOversizedInputCount() {
        let items = (0...LocalListenEvents.maximumEvents).map { event("song-\($0).mp3", Date(timeIntervalSince1970: 0)) }
        XCTAssertNil(LocalListenEventCSV.encode(items))
    }
}
