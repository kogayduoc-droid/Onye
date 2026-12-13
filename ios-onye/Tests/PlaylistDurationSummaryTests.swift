import XCTest
@testable import Onye

final class PlaylistDurationSummaryTests: XCTestCase {
    func testAddsOnlyValidDurationsAndFormatsTotal() {
        var summary = PlaylistDurationSummary()
        [1.5, 3599.9, 61.0].forEach { summary.add($0) }
        XCTAssertEqual(summary.known, 3)
        XCTAssertEqual(summary.unknown, 0)
        XCTAssertEqual(summary.label, "1:01:02")
    }

    func testRejectsUnknownNonFiniteNegativeAndExcessive() {
        var summary = PlaylistDurationSummary()
        [nil, 0, -1, .infinity, .nan, PlaylistDurationSummary.maximumTrackSeconds + 1].forEach { summary.add($0) }
        XCTAssertEqual(summary.known, 0)
        XCTAssertEqual(summary.unknown, 6)
        XCTAssertEqual(summary.label, "Không có dữ liệu")
    }

    func testEmptyAndSubsecondDurationsAreDistinguished() {
        var summary = PlaylistDurationSummary()
        XCTAssertEqual(summary.label, "Không có dữ liệu")
        summary.add(0.5)
        XCTAssertEqual(summary.known, 1)
        XCTAssertEqual(summary.label, "0:00:00")
    }

    func testProcessedCountsValidAndInvalidAttempts() {
        var summary = PlaylistDurationSummary()
        XCTAssertEqual(summary.processed, 0)
        summary.add(nil)
        summary.add(2)
        summary.add(.nan)
        XCTAssertEqual(summary.processed, 3)
        XCTAssertEqual(summary.known, 1)
        XCTAssertEqual(summary.unknown, 2)
    }

    func testBoundaryAndLargeTotals() {
        var summary = PlaylistDurationSummary()
        for _ in 0..<PlaylistDurationSummary.maximumTracks { summary.add(PlaylistDurationSummary.maximumTrackSeconds) }
        XCTAssertEqual(summary.known, 1_000)
        XCTAssertEqual(summary.label, "168000:00:00")
    }
}
