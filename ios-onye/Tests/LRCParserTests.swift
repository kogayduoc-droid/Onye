import XCTest
@testable import Onye

final class LRCParserTests: XCTestCase {
    func testParsingAndSorting() {
        let lines = LRCParser.parse("[00:12.50]Second\n[00:01.2]First\n[ar:Artist]")
        XCTAssertEqual(lines.map(\.text), ["First", "Second"])
        XCTAssertEqual(lines[0].time, 1.2, accuracy: 0.0001)
        XCTAssertEqual(lines[1].time, 12.5, accuracy: 0.0001)
    }

    func testMultipleTimestampsAndOffset() {
        let lines = LRCParser.parse("[offset:-500]\n[00:02.000][00:04.10]Again")
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[0].time, 2.5, accuracy: 0.0001)
        XCTAssertEqual(lines[1].time, 4.6, accuracy: 0.0001)
    }

    func testRejectsInvalidSecondsAndUntimedText() {
        XCTAssertTrue(LRCParser.parse("[00:99.00]Invalid\nPlain text\n[ar:Someone]").isEmpty)
    }

    func testPositiveOffsetClampedAtZero() {
        let lines = LRCParser.parse("[OFFSET:+1000]\n[00:00.25]Here")
        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(lines[0].time, 0, accuracy: 0.0001)
    }
    func testTimestampInLyricsIsNotTreatedAsAdditionalTag() {
        let lines = LRCParser.parse("[00:01.00]It was [01:20] at night\n[00:02]Next")
        XCTAssertEqual(lines.map(\.text), ["It was [01:20] at night", "Next"])
        XCTAssertEqual(lines.map(\.time), [1, 2])
    }
    func testBOMAndStableEqualTimestamps() {
        let lines = LRCParser.parse("\u{FEFF}[00:01]First\n[00:01]Second\n[00:01][00:01]Third")
        XCTAssertEqual(lines.map(\.text), ["First", "Second", "Third", "Third"])
        XCTAssertEqual(lines.map(\.id), [0, 1, 2, 3])
    }
    func testOffsetInLyricsDoesNotChangeTiming() {
        let lines = LRCParser.parse("[00:03]Sing [offset:500] here\n[00:05]Next")
        XCTAssertEqual(lines.map(\.time), [3, 5])
        XCTAssertEqual(lines[0].text, "Sing [offset:500] here")
    }
    func testIndentedMultipleTags() {
        let lines = LRCParser.parse("  [00:02] [00:03] Again")
        XCTAssertEqual(lines.map(\.time), [2, 3])
        XCTAssertEqual(lines.map(\.text), ["Again", "Again"])
    }
    func testActiveLineBinarySearchHandlesEqualTimesAndBounds() {
        let lines = LRCParser.parse("[00:01]First\n[00:01]Second\n[00:05]Third")
        XCTAssertNil(LRCParser.activeLineID(lines, position: 0))
        XCTAssertEqual(LRCParser.activeLineID(lines, position: 1), 1)
        XCTAssertEqual(LRCParser.activeLineID(lines, position: 4), 1)
        XCTAssertEqual(LRCParser.activeLineID(lines, position: 100), 2)
        XCTAssertNil(LRCParser.activeLineID(lines, position: .nan))
        XCTAssertNil(LRCParser.activeLineID([], position: 1))
    }
    func testPositiveAndNegativeOffsetDirections() {
        XCTAssertEqual(LRCParser.parse("[offset:+500]\n[00:02]Hello").first?.time, 1.5)
        XCTAssertEqual(LRCParser.parse("[offset:-500]\n[00:02]Hello").first?.time, 2.5)
    }
    func testOffsetWithMultipleTagsKeepsOrder() {
        let lines = LRCParser.parse("[offset:+250]\n[00:01.000][00:03.100]Line")
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[0].time, 0.75, accuracy: 0.0001)
        XCTAssertEqual(lines[1].time, 2.85, accuracy: 0.0001)
    }
    func testEnhancedWordTimingAndOffset() throws {
        let line = try XCTUnwrap(LRCParser.parse("[offset:+500]\n[00:01.00]<00:01.00>Xin <00:01.50>chào<00:02.00>").first)
        XCTAssertEqual(line.time, 0.5, accuracy: 0.0001)
        XCTAssertEqual(line.text, "Xin chào")
        XCTAssertEqual(line.words.map(\.text), ["Xin ", "chào"])
        XCTAssertEqual(line.words[0].time, 0.5, accuracy: 0.0001)
        XCTAssertEqual(line.words[1].time, 1.0, accuracy: 0.0001)
    }
    func testEnhancedPrefixUnicodeAndInvalidOrderFallback() throws {
        let line = try XCTUnwrap(LRCParser.parse("[00:01]Hát <00:01.5>đi").first)
        XCTAssertEqual(line.text, "Hát đi")
        XCTAssertEqual(line.words.map(\.text), ["Hát ", "đi"])
        let raw = "<00:02>B<00:01>A"
        let invalid = try XCTUnwrap(LRCParser.parse("[00:01]" + raw).first)
        XCTAssertEqual(invalid.text, raw)
        XCTAssertTrue(invalid.words.isEmpty)
        let repeated = LRCParser.parse("[00:01][00:03]<00:01>Xin")
        XCTAssertEqual(repeated.map(\.text), ["<00:01>Xin", "<00:01>Xin"])
        XCTAssertTrue(repeated.allSatisfy { $0.words.isEmpty })
    }
    func testEnhancedInvalidSecondsAndNonWordLyricsRemainVisible() throws {
        let invalid = try XCTUnwrap(LRCParser.parse("[00:01]<00:99>bad").first)
        XCTAssertEqual(invalid.text, "<00:99>bad")
        XCTAssertTrue(invalid.words.isEmpty)
        let regular = try XCTUnwrap(LRCParser.parse("[00:01]Hello <world>").first)
        XCTAssertEqual(regular.text, "Hello <world>")
        XCTAssertTrue(regular.words.isEmpty)
    }
    func testAdjacentDistinctTimestampsAndBounds() {
        let lines = LRCParser.parse("[00:01]First\n[00:01]Other\n[00:05]Last")
        XCTAssertEqual(LRCParser.adjacentTime(lines, position: 1, forward: true), 5)
        XCTAssertNil(LRCParser.adjacentTime(lines, position: 1, forward: false))
        XCTAssertEqual(LRCParser.adjacentTime(lines, position: 2, forward: false), 1)
        XCTAssertEqual(LRCParser.adjacentTime(lines, position: 5, forward: false), 1)
        XCTAssertNil(LRCParser.adjacentTime(lines, position: 5, forward: true))
        XCTAssertEqual(LRCParser.adjacentTime(lines, position: 0, forward: true), 1)
        XCTAssertNil(LRCParser.adjacentTime(lines, position: .nan, forward: true))
        XCTAssertNil(LRCParser.adjacentTime([], position: 0, forward: false))
    }
}
