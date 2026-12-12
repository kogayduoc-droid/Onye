import Foundation
import XCTest
@testable import Onye

final class DownloadLimitsTests: XCTestCase {
    func testUnknownExpectedSizeUsesActualBytes() {
        XCTAssertFalse(DownloadLimits.exceeds(written: 99, expected: -1, maximum: 100))
        XCTAssertTrue(DownloadLimits.exceeds(written: 101, expected: -1, maximum: 100))
    }
    func testKnownExpectedSizeCanBeRejectedEarly() {
        XCTAssertTrue(DownloadLimits.exceeds(written: 1, expected: 101, maximum: 100))
        XCTAssertFalse(DownloadLimits.exceeds(written: 100, expected: 100, maximum: 100))
    }
    func testCancelledDownloaderCannotStartTwice() async {
        let download = BoundedDownload(maximum: 100) { _, _ in }
        download.cancel()
        let url = URL(string: "https://example.invalid")!
        do {
            _ = try await download.start(url: url)
            XCTFail("Expected cancelled")
        } catch BoundedDownload.Failure.cancelled {} catch { XCTFail("Unexpected error: \(error)") }
        do {
            _ = try await download.start(url: url)
            XCTFail("Expected alreadyStarted")
        } catch BoundedDownload.Failure.alreadyStarted {} catch { XCTFail("Unexpected error: \(error)") }
    }
    func testProgressIsRateLimitedButFinalUpdateIsDelivered() {
        var gate = DownloadProgressGate()
        XCTAssertTrue(gate.shouldReport(now: 1, written: 1, expected: 100))
        XCTAssertFalse(gate.shouldReport(now: 1.1, written: 50, expected: 100))
        XCTAssertTrue(gate.shouldReport(now: 1.11, written: 100, expected: 100))
        XCTAssertTrue(gate.shouldReport(now: 2, written: 200, expected: -1))
        XCTAssertFalse(gate.shouldReport(now: .nan, written: 0, expected: -1))
    }
    func testInvalidDownloadRequestRejected() async {
        let transfer = BoundedDownload(maximum: 100) { _, _ in }
        do {
            _ = try await transfer.start(url: URL(string: "http://example.invalid")!)
            XCTFail("Expected invalid request")
        } catch BoundedDownload.Failure.invalidRequest {} catch { XCTFail("Unexpected error") }
    }
}
