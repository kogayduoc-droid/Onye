import XCTest
@testable import Onye

final class LyricsShareTests: XCTestCase {
    func testSelectedLinesUseOriginalOrderAndMetadataIsOptional() {
        let lines = [LyricLine(id: 0, time: 0, text: "Một"), LyricLine(id: 1, time: 1, text: "Hai"), LyricLine(id: 2, time: 2, text: "Ba")]
        XCTAssertEqual(LyricsSharePolicy.quote(lines: lines, selected: [2, 0], title: "Bài", artist: "Ca sĩ", includeMetadata: false), "Một\nBa")
        XCTAssertEqual(LyricsSharePolicy.quote(lines: lines, selected: [2], title: "Bài", artist: "Ca sĩ", includeMetadata: true), "Ba\n\nBài — Ca sĩ")
        XCTAssertEqual(LyricsSharePolicy.quote(lines: lines, selected: [], title: "Bài", artist: nil, includeMetadata: true), "")
    }
    func testLimitsLinesAndTextLength() {
        let lines = (0..<10).map { LyricLine(id: $0, time: Double($0), text: String(repeating: "x", count: 400)) }
        let quote = LyricsSharePolicy.quote(lines: lines, selected: Set(0..<10), title: nil, artist: nil, includeMetadata: false)
        XCTAssertEqual(quote.count, LyricsSharePolicy.maximumCharacters)
        let short = (0..<10).map { LyricLine(id: $0, time: 0, text: String($0)) }
        XCTAssertEqual(LyricsSharePolicy.quote(lines: short, selected: Set(0..<10), title: nil, artist: nil, includeMetadata: false).components(separatedBy: "\n").count, 8)
    }
}
