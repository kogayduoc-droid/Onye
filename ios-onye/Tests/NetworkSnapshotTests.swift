import XCTest
@testable import Onye

final class NetworkSnapshotTests: XCTestCase {
    func testLabelsDoNotClaimServerIsReachable() {
        XCTAssertEqual(NetworkSnapshot(connection: .offline, isExpensive: false).label, "Thiết bị chưa có kết nối mạng")
        XCTAssertEqual(NetworkSnapshot(connection: .cellular, isExpensive: true).label, "Đang dùng dữ liệu di động")
        XCTAssertEqual(NetworkSnapshot(connection: .wifi, isExpensive: true).label, "Wi-Fi có thể tốn dữ liệu")
    }
    func testWifiDownloadPolicyRejectsUncertainOrExpensiveConnections() {
        XCTAssertTrue(NetworkSnapshot(connection: .wifi, isExpensive: false).permitsWifiOnlyDownload)
        XCTAssertFalse(NetworkSnapshot(connection: .wifi, isExpensive: true).permitsWifiOnlyDownload)
        XCTAssertFalse(NetworkSnapshot(connection: .checking, isExpensive: false).permitsWifiOnlyDownload)
        XCTAssertFalse(NetworkSnapshot(connection: .offline, isExpensive: false).permitsWifiOnlyDownload)
        XCTAssertFalse(NetworkSnapshot(connection: .cellular, isExpensive: false).permitsWifiOnlyDownload)
        XCTAssertFalse(NetworkSnapshot(connection: .other, isExpensive: false).permitsWifiOnlyDownload)
    }
}
