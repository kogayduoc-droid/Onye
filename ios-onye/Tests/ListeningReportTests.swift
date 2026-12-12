import Foundation
import XCTest
@testable import Onye

final class ListeningReportTests: XCTestCase {
    func testCSVQuotingAndFormulaDefense() throws {
        let row = ListeningReportRow(id: "a,1.mp3", title: " =1+1", artist: "A \"B\"", album: "line\n2", available: true, count: 2, lastListen: 0)
        let data = try XCTUnwrap(ListeningReport.encode([row]))
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(text.contains("\"a,1.mp3\",\"' =1+1\",\"A \"\"B\"\"\",\"line\n2\",yes,2,1970-01-01T00:00:00Z"))
        XCTAssertEqual(ListeningReport.cell("\ttext"), "\"'\ttext\"")
    }
    func testMissingAndInvalidRows() throws {
        let row = ListeningReportRow(id: "missing.mp3", title: "", artist: "", album: "", available: false, count: nil, lastListen: nil)
        let text = try XCTUnwrap(String(data: XCTUnwrap(ListeningReport.encode([row])), encoding: .utf8))
        XCTAssertTrue(text.contains("no,,"))
        let invalid = ListeningReportRow(id: "a", title: "", artist: "", album: "", available: true, count: -1, lastListen: nil)
        XCTAssertNil(ListeningReport.encode([invalid]))
        let huge = ListeningReportRow(id: "a", title: String(repeating: "x", count: 8001), artist: "", album: "", available: true, count: 1, lastListen: nil)
        XCTAssertNil(ListeningReport.encode([huge]))
    }
}
