import Foundation
import XCTest
@testable import Onye

final class DuplicateAudioReportExportTests: XCTestCase {
    func testExportsAllGroupsAndEscapesSpreadsheetCells() throws {
        let groups = [DuplicateAudioGroup(id: "digest", filenames: ["=danger.mp3", "hello,world.mp3"], size: 12)]
        let report = DuplicateAudioReport(groups: groups, checked: 3, hashed: 2, unreadable: 0, sizeLimitSkipped: 0, unprocessed: 1, cancelled: true)
        let data = try XCTUnwrap(DuplicateAudioReportExport.csv(report, generatedAt: Date(timeIntervalSince1970: 0)))
        XCTAssertTrue(data.starts(with: [0xef, 0xbb, 0xbf]))
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(text.contains("'=danger.mp3"))
        XCTAssertTrue(text.contains("hello,world.mp3"))
        XCTAssertTrue(text.contains("1970-01-01T00:00:00Z"))
        XCTAssertFalse(text.contains("digest"))
        XCTAssertTrue(text.contains("yes"))
    }
    func testRejectsInvalidGroups() {
        let group = DuplicateAudioGroup(id: "x", filenames: ["only-one"], size: 1)
        let report = DuplicateAudioReport(groups: [group], checked: 1, hashed: 1, unreadable: 0, sizeLimitSkipped: 0, unprocessed: 0, cancelled: false)
        XCTAssertNil(DuplicateAudioReportExport.csv(report, generatedAt: Date()))
    }
}
