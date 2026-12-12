import Foundation
import XCTest
@testable import Onye

final class LastRecordedListensTests: XCTestCase {
    private func calendar(offset: Int = 0) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: offset)!
        return calendar
    }

    func testGroupsAndOrdersByDayAndTimestamp() throws {
        let groups = try XCTUnwrap(LastRecordedListens.days(availableIDs: ["a", "b", "c"], timestamps: ["a": 172_800, "b": 172_801, "c": 86_401], calendar: calendar()))
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(groups[0].entries.map(\.id), ["b", "a"])
        XCTAssertEqual(groups[1].entries.map(\.id), ["c"])
    }
    func testHonorsTimeZoneDayBoundary() throws {
        let times: [String: Double] = ["a": 86_399, "b": 86_400]
        let utc = try XCTUnwrap(LastRecordedListens.days(availableIDs: ["a", "b"], timestamps: times, calendar: calendar()))
        let vietnam = try XCTUnwrap(LastRecordedListens.days(availableIDs: ["a", "b"], timestamps: times, calendar: calendar(offset: 7 * 3600)))
        XCTAssertEqual(utc.count, 2)
        XCTAssertEqual(vietnam.count, 1)
        XCTAssertEqual(vietnam[0].entries.map(\.id), ["b", "a"])
    }
    func testRejectsMissingAmbiguousAndInvalid() throws {
        let values: [String: Double] = ["duplicate": 100, "missing": 101, "nan": .nan, "negative": -1, "tooLate": LocalLastListens.maximumTimestamp + 1, "ok": 5]
        let groups = try XCTUnwrap(LastRecordedListens.days(availableIDs: ["duplicate", "duplicate", "nan", "negative", "tooLate", "ok"], timestamps: values, calendar: calendar()))
        XCTAssertEqual(groups.flatMap(\.entries).map(\.id), ["ok"])
    }
    func testTiesHaveDeterministicOrderAndEmptyIsValid() throws {
        let groups = try XCTUnwrap(LastRecordedListens.days(availableIDs: ["b", "a"], timestamps: ["a": 100, "b": 100], calendar: calendar()))
        XCTAssertEqual(groups[0].entries.map(\.id), ["a", "b"])
        XCTAssertTrue(try XCTUnwrap(LastRecordedListens.days(availableIDs: [], timestamps: [:], calendar: calendar())).isEmpty)
    }
    func testLimitRefusesRatherThanTruncates() {
        let ids = Array(repeating: "a", count: LastRecordedListens.maximumEntries + 1)
        XCTAssertNil(LastRecordedListens.days(availableIDs: ids, timestamps: [:], calendar: calendar()))
    }
}
