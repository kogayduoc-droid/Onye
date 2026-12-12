import XCTest
@testable import Onye

final class PlaylistReportTests: XCTestCase {
    func testOrderMissingAndSpreadsheetSafety() throws {
        let rows = [PlaylistReportRow(filename: "a.mp3", title: "=SUM(1,2)", artist: "A \"B\"", album: "", available: true),
                    PlaylistReportRow(filename: "missing.mp3", title: "", artist: "", album: "", available: false)]
        let text = try XCTUnwrap(String(data: XCTUnwrap(PlaylistReport.encode(rows)), encoding: .utf8))
        XCTAssertTrue(text.contains("1,\"a.mp3\",\"'=SUM(1,2)\",\"A \"\"B\"\"\",\"\",yes\r\n"))
        XCTAssertTrue(text.contains("2,\"missing.mp3\",\"\",\"\",\"\",no\r\n"))
    }
    func testRejectsOversizedInput() {
        let row = PlaylistReportRow(filename: "a", title: String(repeating: "x", count: 8_001), artist: "", album: "", available: true)
        XCTAssertNil(PlaylistReport.encode([row]))
        let normal = PlaylistReportRow(filename: "a", title: "", artist: "", album: "", available: true)
        XCTAssertNil(PlaylistReport.encode(Array(repeating: normal, count: PlaylistPolicy.maximumTracks + 1)))
    }
}
