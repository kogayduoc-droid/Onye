import XCTest
@testable import Onye

final class DownloadQuotaTests: XCTestCase {
    func testRemainingAndSaturation() {
        XCTAssertEqual(DownloadQuota.remaining(gibibytes: 1, sizes: []), 1_073_741_824)
        XCTAssertEqual(DownloadQuota.remaining(gibibytes: 1, sizes: [100, 200]), 1_073_741_524)
        XCTAssertEqual(DownloadQuota.remaining(gibibytes: 1, sizes: [1_073_741_824]), 0)
        XCTAssertEqual(DownloadQuota.remaining(gibibytes: 1, sizes: [1_073_741_825]), 0)
    }
    func testUnreadableInvalidAndOverflowFailClosed() {
        XCTAssertNil(DownloadQuota.remaining(gibibytes: 1, sizes: [nil]))
        XCTAssertNil(DownloadQuota.remaining(gibibytes: 1, sizes: [-1]))
        XCTAssertNil(DownloadQuota.remaining(gibibytes: 1, sizes: [Int64.max, 1]))
        XCTAssertNil(DownloadQuota.remaining(gibibytes: 0, sizes: []))
        XCTAssertNil(DownloadQuota.remaining(gibibytes: 99, sizes: []))
        XCTAssertTrue(DownloadQuota.valid(0))
        XCTAssertFalse(DownloadQuota.valid(-1))
    }
}
