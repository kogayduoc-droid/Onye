import XCTest
@testable import Onye

final class LyricsImportTests: XCTestCase {
    func testImportPlainUTF8WithBOM() throws {
        let result = try LyricsImport.prepare(Data("\u{FEFF}One\n\n Two".utf8), fileExtension: "TXT")
        XCTAssertFalse(result.isTimed)
        XCTAssertEqual(result.lines.map(\.text), ["One", "Two"])
        XCTAssertTrue(result.storedText.hasPrefix(LyricsImport.plainMarker))
    }
    func testImportTimedLRC() throws {
        let result = try LyricsImport.prepare(Data("[00:01.50]Hello".utf8), fileExtension: "lrc")
        XCTAssertTrue(result.isTimed)
        XCTAssertEqual(result.lines.first?.text, "Hello")
    }
    func testEmbeddedMixedTimedAndPlainKeepsAllLines() throws {
        let mixed = try LyricsImport.prepareEmbedded(Data("[00:01.00]Timed\nUntimed line".utf8))
        XCTAssertFalse(mixed.isTimed)
        XCTAssertEqual(mixed.lines.map(\.text), ["[00:01.00]Timed", "Untimed line"])
        let valid = try LyricsImport.prepareEmbedded(Data("[ar:Artist]\n[00:01.00]Timed\n[00:02.00]Next".utf8))
        XCTAssertTrue(valid.isTimed)
        XCTAssertEqual(valid.lines.map(\.text), ["Timed", "Next"])
        let invalid = try LyricsImport.prepareEmbedded(Data("[00:01]Good\n[00:99]Keep me".utf8))
        XCTAssertFalse(invalid.isTimed)
        XCTAssertEqual(invalid.lines.count, 2)
        let plain = try LyricsImport.prepareEmbedded(Data("Only text".utf8))
        XCTAssertFalse(plain.isTimed)
    }
    func testRejectInvalidAndExcessiveContent() {
        XCTAssertThrowsError(try LyricsImport.prepare(Data([0xff]), fileExtension: "txt"))
        XCTAssertThrowsError(try LyricsImport.prepare(Data("plain".utf8), fileExtension: "lrc"))
        XCTAssertThrowsError(try LyricsImport.prepare(Data("anything".utf8), fileExtension: "pdf"))
        XCTAssertThrowsError(try LyricsImport.prepare(Data(repeating: 65, count: 1_000_001), fileExtension: "txt"))
        XCTAssertTrue(LyricsImport.plainLines(String(repeating: "a", count: 4001)).isEmpty)
        XCTAssertTrue(LRCParser.parse(String(repeating: "[00:01]", count: 10_001) + "x").isEmpty)
    }
}
