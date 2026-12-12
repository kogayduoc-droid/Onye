import Foundation
import XCTest
@testable import Onye

final class SleepTimerPolicyTests: XCTestCase {
    func testMinutesValidationAndBounds() {
        XCTAssertEqual(SleepTimerPolicy.minutes(from: " 720 "), 720)
        XCTAssertEqual(SleepTimerPolicy.minutes(from: "1"), 1)
        for input in ["", "0", "721", "-1", "1.5", "１２", "9999999999999999999999999999"] {
            XCTAssertNil(SleepTimerPolicy.minutes(from: input))
        }
        XCTAssertNil(SleepTimerPolicy.seconds(minutes: Int.max))
        XCTAssertEqual(SleepTimerPolicy.seconds(minutes: 720), 43_200)
    }
    func testRemainingLabel() {
        let now = Date(timeIntervalSince1970: 1_000)
        XCTAssertEqual(SleepTimerPolicy.remainingLabel(until: now.addingTimeInterval(65), now: now), "1:05")
        XCTAssertEqual(SleepTimerPolicy.remainingLabel(until: now.addingTimeInterval(3_661), now: now), "1:01:01")
        XCTAssertEqual(SleepTimerPolicy.remainingLabel(until: now, now: now), "Đến hạn dừng")
    }
    func testExpiryForInterruptionResume() {
        let now = Date(timeIntervalSince1970: 1_000)
        XCTAssertFalse(SleepTimerPolicy.hasExpired(nil, now: now))
        XCTAssertFalse(SleepTimerPolicy.hasExpired(now.addingTimeInterval(1), now: now))
        XCTAssertTrue(SleepTimerPolicy.hasExpired(now, now: now))
        XCTAssertTrue(SleepTimerPolicy.hasExpired(now.addingTimeInterval(-1), now: now))
    }
    func testTrackCountAndNaturalCompletion() {
        XCTAssertEqual(SleepTimerPolicy.tracks(from: " 100 "), 100)
        XCTAssertEqual(SleepTimerPolicy.tracks(from: "1"), 1)
        for invalid in ["0", "101", "-1", "1.5", "１２", "1000", ""] {
            XCTAssertNil(SleepTimerPolicy.tracks(from: invalid))
        }
        XCTAssertEqual(SleepTimerPolicy.afterNaturalEnd(remaining: 3), 2)
        XCTAssertEqual(SleepTimerPolicy.afterNaturalEnd(remaining: 2), 1)
        XCTAssertNil(SleepTimerPolicy.afterNaturalEnd(remaining: 1))
        XCTAssertNil(SleepTimerPolicy.afterNaturalEnd(remaining: 0))
        XCTAssertNil(SleepTimerPolicy.afterNaturalEnd(remaining: 101))
    }
}

extension SleepTimerPolicyTests {
    func testNextClockTimeTodayTomorrowAndExactMinute() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2025, month: 1, day: 1, hour: 20, minute: 30)))
        let later = try XCTUnwrap(SleepTimerPolicy.nextClockDeadline(hour: 21, minute: 15, now: now, calendar: calendar))
        XCTAssertEqual(later.timeIntervalSince(now), 45 * 60)
        let tomorrow = try XCTUnwrap(SleepTimerPolicy.nextClockDeadline(hour: 7, minute: 0, now: now, calendar: calendar))
        XCTAssertEqual(tomorrow.timeIntervalSince(now), 10.5 * 3_600)
        let same = try XCTUnwrap(SleepTimerPolicy.nextClockDeadline(hour: 20, minute: 30, now: now, calendar: calendar))
        XCTAssertEqual(same.timeIntervalSince(now), 24 * 3_600)
        XCTAssertNil(SleepTimerPolicy.nextClockDeadline(hour: 24, minute: 0, now: now, calendar: calendar))
        XCTAssertNil(SleepTimerPolicy.nextClockDeadline(hour: 1, minute: 60, now: now, calendar: calendar))
    }
    func testClockBoundaryAndLongRemainingLabel() {
        let now = Date(timeIntervalSince1970: 1_000)
        XCTAssertFalse(SleepTimerPolicy.validDeadline(now, now: now))
        XCTAssertTrue(SleepTimerPolicy.validDeadline(now.addingTimeInterval(27 * 3_600), now: now))
        XCTAssertFalse(SleepTimerPolicy.validDeadline(now.addingTimeInterval(27 * 3_600 + 1), now: now))
        XCTAssertEqual(SleepTimerPolicy.remainingLabel(until: now.addingTimeInterval(25 * 3_600), now: now), "25:00:00")
    }
    func testDaylightSavingGapReturnsExplicitFutureDeadline() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2025, month: 3, day: 9, hour: 0, minute: 0)))
        let next = try XCTUnwrap(SleepTimerPolicy.nextClockDeadline(hour: 2, minute: 30, now: now, calendar: calendar))
        XCTAssertGreaterThan(next, now)
        XCTAssertTrue(SleepTimerPolicy.validDeadline(next, now: now))
    }
}
