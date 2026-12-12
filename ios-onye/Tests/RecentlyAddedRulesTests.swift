import Foundation
import XCTest
@testable import Onye

final class RecentlyAddedRulesTests: XCTestCase {
    private var utc: Calendar { RecentlyAddedRules.calendar(timeZone: TimeZone(secondsFromGMT: 0)!) }
    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }
    func testLocalDaysWeeksAndMonths() {
        let cal = utc
        let now = date(2026, 12, 10, calendar: cal) // Thursday
        func bucket(_ year: Int, _ month: Int, _ day: Int) -> RecentlyAddedBucket {
            RecentlyAddedRules.bucket(date(year, month, day, calendar: cal), now: now, calendar: cal)
        }
        XCTAssertEqual(bucket(2026, 12, 11), .future)
        XCTAssertEqual(bucket(2026, 12, 10), .today)
        XCTAssertEqual(bucket(2026, 12, 9), .yesterday)
        XCTAssertEqual(bucket(2026, 12, 7), .thisWeek)
        XCTAssertEqual(bucket(2026, 12, 6), .lastWeek)
        XCTAssertEqual(bucket(2026, 11, 30), .lastWeek)
        XCTAssertEqual(bucket(2026, 11, 29), .month(2026, 11))
        XCTAssertEqual(bucket(2025, 12, 1), .month(2025, 12))
        XCTAssertEqual(RecentlyAddedRules.bucket(nil, now: now, calendar: cal), .unknown)
        XCTAssertEqual(RecentlyAddedRules.bucket(Date(timeIntervalSince1970: .infinity), now: now, calendar: cal), .unknown)
    }
    func testMondayAndDaylightSavingBoundaries() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let cal = RecentlyAddedRules.calendar(timeZone: zone)
        let now = date(2026, 3, 9, hour: 1, calendar: cal)
        let yesterday = date(2026, 3, 8, hour: 1, calendar: cal)
        let twoDaysAgo = date(2026, 3, 7, hour: 1, calendar: cal)
        XCTAssertEqual(RecentlyAddedRules.bucket(yesterday, now: now, calendar: cal), .yesterday)
        XCTAssertEqual(RecentlyAddedRules.bucket(twoDaysAgo, now: now, calendar: cal), .lastWeek)
    }
    func testSectionOrderIncludingFutureAndUnknown() {
        let input: [RecentlyAddedBucket] = [.unknown, .month(2024, 12), .today, .month(2025, 2), .future, .lastWeek, .yesterday]
        XCTAssertEqual(input.sorted(by: RecentlyAddedRules.less), [.future, .today, .yesterday, .lastWeek, .month(2025, 2), .month(2024, 12), .unknown])
        XCTAssertFalse(RecentlyAddedRules.less(.today, .today))
    }
    func testBucketFiltersAreExclusiveAndAllKeepsUnknownAndFuture() {
        let buckets: [RecentlyAddedBucket] = [.today, .yesterday, .thisWeek, .lastWeek, .month(2025, 12), .future, .unknown]
        for bucket in buckets {
            XCTAssertTrue(RecentlyAddedFilter.all.includes(bucket))
            XCTAssertEqual(RecentlyAddedFilter.allCases.filter { $0 != .all && $0.includes(bucket) }.count, 1)
        }
        XCTAssertTrue(RecentlyAddedFilter.older.includes(.month(2026, 1)))
        XCTAssertFalse(RecentlyAddedFilter.thisWeek.includes(.yesterday))
        XCTAssertFalse(RecentlyAddedFilter.older.includes(.unknown))
    }

}
