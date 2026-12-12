import XCTest
@testable import Onye

final class EmbeddedID3LyricsTests: XCTestCase {
    private func header(_ size: Int, version: UInt8 = 3, flags: UInt8 = 0) -> Data {
        Data([73, 68, 51, version, 0, flags, UInt8((size >> 21) & 127), UInt8((size >> 14) & 127), UInt8((size >> 7) & 127), UInt8(size & 127)])
    }
    private func frame(_ id: String, _ body: [UInt8], version: UInt8 = 3, flags: UInt8 = 0) -> Data {
        let n = body.count
        let size = version == 4 ? [UInt8((n >> 21) & 127), UInt8((n >> 14) & 127), UInt8((n >> 7) & 127), UInt8(n & 127)] : [UInt8((n >> 24) & 255), UInt8((n >> 16) & 255), UInt8((n >> 8) & 255), UInt8(n & 255)]
        return Data(Array(id.utf8) + size + [0, flags] + body)
    }
    func testID3Version22LyricsAndMalformedFrame() throws {
        func frame22(_ id: String, _ body: [UInt8]) -> Data {
            let n = body.count
            return Data(Array(id.utf8) + [UInt8((n >> 16) & 255), UInt8((n >> 8) & 255), UInt8(n & 255)] + body)
        }
        let plain = frame22("ULT", [0, 101, 110, 103, 0] + Array("Hello".utf8))
        let text = frame22("TXX", [0] + Array("LYRICS".utf8) + [0] + Array("Other".utf8))
        let synced = frame22("SLT", [0, 101, 110, 103, 2, 1, 0, 65, 0, 0, 0, 3, 232])
        let tag = plain + text + synced
        let values = try EmbeddedID3Lyrics.parse(header: header(tag.count, version: 2), tag: tag)
        XCTAssertEqual(values.count, 3)
        XCTAssertEqual(values[0].result.lines.first?.text, "Hello")
        XCTAssertTrue(values[2].result.isTimed)
        let broken = Data([85, 76, 84, 0, 0, 50, 1])
        XCTAssertThrowsError(try EmbeddedID3Lyrics.parse(header: header(broken.count, version: 2), tag: broken))
        XCTAssertThrowsError(try EmbeddedID3Lyrics.tagLength(header(tag.count, version: 2, flags: 0x40)))
    }
    func testPlainAndSyncedFrames() throws {
        let plain = frame("USLT", [3, 101, 110, 103, 0] + Array("Hello\nWorld".utf8))
        let timed = frame("TXXX", [3] + Array("LYRICS".utf8) + [0] + Array("[00:01.00]Hello".utf8))
        let tag = plain + timed
        let results = try EmbeddedID3Lyrics.parse(header: header(tag.count), tag: tag)
        XCTAssertEqual(results.count, 2)
        XCTAssertFalse(results[0].result.isTimed)
        XCTAssertTrue(results[1].result.isTimed)
        XCTAssertEqual(results[0].result.lines.first?.text, "Hello")
    }
    func testUTF16AndV24() throws {
        let descriptor: [UInt8] = [0xff, 0xfe, 0, 0]
        let text: [UInt8] = [0x48, 0, 0x69, 0]
        let tag = frame("USLT", [1, 101, 110, 103] + descriptor + text, version: 4)
        let results = try EmbeddedID3Lyrics.parse(header: header(tag.count, version: 4), tag: tag)
        XCTAssertEqual(results.first?.result.lines.first?.text, "Hi")
    }
    func testSkipsUnsupportedFlagsAndRejectsTruncation() throws {
        let tag = frame("USLT", [3, 101, 110, 103, 0, 65], flags: 1)
        XCTAssertTrue(try EmbeddedID3Lyrics.parse(header: header(tag.count), tag: tag).isEmpty)
        XCTAssertThrowsError(try EmbeddedID3Lyrics.parse(header: header(tag.count + 1), tag: tag))
        XCTAssertThrowsError(try EmbeddedID3Lyrics.parse(header: header(tag.count, version: 4, flags: 0x10), tag: tag))
        XCTAssertThrowsError(try EmbeddedID3Lyrics.tagLength(Data("not an ID3".utf8)))
    }
    func testUnsynchronisationForVersionThreeAndFour() throws {
        // Encoded FF 00 becomes FF; the following 00 is retained when both exist.
        XCTAssertEqual(EmbeddedID3Lyrics.deUnsynchronise([1, 255, 0, 0, 2]), [1, 255, 0, 2])
        let original: [UInt8] = [0, 101, 110, 103, 0, 65, 255, 66]
        let plainFrame = frame("USLT", original)
        var escaped: [UInt8] = []
        for byte in plainFrame { escaped.append(byte); if byte == 255 { escaped.append(0) } }
        let tag3 = Data(escaped)
        let result3 = try XCTUnwrap(EmbeddedID3Lyrics.parse(header: header(tag3.count, flags: 0x80), tag: tag3).first)
        XCTAssertEqual(result3.result.lines.first?.text, "AÿB")
        let encodedBody: [UInt8] = [0, 101, 110, 103, 0, 65, 255, 0, 66]
        let tag4 = frame("USLT", encodedBody, version: 4, flags: 0x02)
        let result4 = try XCTUnwrap(EmbeddedID3Lyrics.parse(header: header(tag4.count, version: 4), tag: tag4).first)
        XCTAssertEqual(result4.result.lines.first?.text, "AÿB")
        let global4 = frame("USLT", encodedBody, version: 4)
        XCTAssertEqual(try EmbeddedID3Lyrics.parse(header: header(global4.count, version: 4, flags: 0x80), tag: global4).first?.result.lines.first?.text, "AÿB")
    }
    func testSYLTMillisecondsConvertsToTimedLines() throws {
        let body: [UInt8] = [3, 101, 110, 103, 2, 1, 0] + Array("Hello".utf8) + [0, 0, 0, 3, 232] + Array("World".utf8) + [0, 0, 0, 7, 208]
        let tag = frame("SYLT", body)
        let result = try XCTUnwrap(EmbeddedID3Lyrics.parse(header: header(tag.count), tag: tag).first)
        XCTAssertTrue(result.result.isTimed)
        XCTAssertEqual(result.result.lines.map(\.text), ["Hello", "World"])
        XCTAssertEqual(result.result.lines.map(\.time), [1, 2])
    }
    func testSYLTRejectsFramesOutOfOrderAndWrongFormat() throws {
        let first = Array("A".utf8) + [UInt8(0), 0, 0, 7, 208]
        let second = Array("B".utf8) + [UInt8(0), 0, 0, 3, 232]
        let outOfOrder = frame("SYLT", [3, 101, 110, 103, 2, 1, 0] + first + second)
        XCTAssertTrue(try EmbeddedID3Lyrics.parse(header: header(outOfOrder.count), tag: outOfOrder).isEmpty)
        let frameTimed = frame("SYLT", [3, 101, 110, 103, 1, 1, 0] + first)
        XCTAssertTrue(try EmbeddedID3Lyrics.parse(header: header(frameTimed.count), tag: frameTimed).isEmpty)
        let truncated = frame("SYLT", [3, 101, 110, 103, 2, 1, 0, 65, 0, 0])
        XCTAssertTrue(try EmbeddedID3Lyrics.parse(header: header(truncated.count), tag: truncated).isEmpty)
    }
    func testSYLTRejectsAmbiguousNestedTiming() throws {
        let body: [UInt8] = [3, 101, 110, 103, 2, 1, 0] + Array("[00:01]Bad".utf8) + [0, 0, 0, 3, 232]
        let tag = frame("SYLT", body)
        XCTAssertTrue(try EmbeddedID3Lyrics.parse(header: header(tag.count), tag: tag).isEmpty)
    }
    func testIgnoresOtherTextFields() throws {
        let tag = frame("TXXX", [3] + Array("COMMENT".utf8) + [0] + Array("Not lyrics".utf8))
        XCTAssertTrue(try EmbeddedID3Lyrics.parse(header: header(tag.count), tag: tag).isEmpty)
    }
}
