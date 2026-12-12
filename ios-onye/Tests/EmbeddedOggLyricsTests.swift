import XCTest
@testable import Onye

final class EmbeddedOggLyricsTests: XCTestCase {
    private func little(_ n: Int) -> [UInt8] { [UInt8(n & 255), UInt8((n >> 8) & 255), UInt8((n >> 16) & 255), UInt8((n >> 24) & 255)] }
    private func comments(_ text: String) -> [UInt8] {
        let value = Array(("LYRICS=" + text).utf8)
        return little(0) + little(1) + little(value.count) + value
    }
    private func page(flags: UInt8, seq: Int, lacing: [UInt8], body: [UInt8], serial: Int = 99) -> Data {
        var header: [UInt8] = [79, 103, 103, 83, 0, flags] + Array(repeating: 0, count: 8)
        header += little(serial) + little(seq) + [0, 0, 0, 0, UInt8(lacing.count)]
        return Data(header + lacing + body)
    }
    private var opusHead: [UInt8] { Array("OpusHead".utf8) + Array(repeating: 0, count: 11) }
    func testOpusAndPadding() throws {
        let tags = Array("OpusTags".utf8) + comments("Hi") + [0, 1, 2]
        let bytes = page(flags: 2, seq: 0, lacing: [UInt8(opusHead.count), UInt8(tags.count)], body: opusHead + tags)
        let result = try EmbeddedOggLyrics.parse(bytes)
        XCTAssertEqual(result.first?.result.lines.first?.text, "Hi")
    }
    func testVorbisFraming() throws {
        let head: [UInt8] = [1] + Array("vorbis".utf8) + Array(repeating: 0, count: 23)
        let tags = [UInt8(3)] + Array("vorbis".utf8) + comments("[00:01.00]Line") + [1]
        let bytes = page(flags: 2, seq: 0, lacing: [UInt8(head.count), UInt8(tags.count)], body: head + tags)
        XCTAssertTrue(try XCTUnwrap(EmbeddedOggLyrics.parse(bytes).first).result.isTimed)
    }
    func testPacketContinuesAcrossPages() throws {
        let tags = Array("OpusTags".utf8) + comments(String(repeating: "A", count: 300))
        let first = page(flags: 2, seq: 0, lacing: [UInt8(opusHead.count), 255], body: opusHead + Array(tags.prefix(255)))
        let tail = Array(tags.dropFirst(255))
        let second = page(flags: 1, seq: 1, lacing: [UInt8(tail.count)], body: tail)
        XCTAssertEqual(try EmbeddedOggLyrics.parse(first + second).first?.result.lines.first?.text.count, 300)
        let wrongSeq = page(flags: 1, seq: 5, lacing: [UInt8(tail.count)], body: tail)
        XCTAssertThrowsError(try EmbeddedOggLyrics.parse(first + wrongSeq))
        let wrongSerial = page(flags: 1, seq: 1, lacing: [UInt8(tail.count)], body: tail, serial: 100)
        XCTAssertThrowsError(try EmbeddedOggLyrics.parse(first + wrongSerial))
    }
    func testMalformedAndUnrecognizedRejected() {
        XCTAssertThrowsError(try EmbeddedOggLyrics.parse(Data([79, 103, 103, 83])))
        let bytes = page(flags: 2, seq: 0, lacing: [3], body: [1, 2, 3])
        XCTAssertThrowsError(try EmbeddedOggLyrics.parse(bytes))
        XCTAssertThrowsError(try EmbeddedFLACLyrics.parseComments(Data([0, 0, 0, 0, 0, 0, 0, 0]), suffix: .vorbisFraming))
    }
}
