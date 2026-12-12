import XCTest
@testable import Onye

final class EmbeddedFLACLyricsTests: XCTestCase {
    private func little(_ n: Int) -> [UInt8] { [UInt8(n & 255), UInt8((n >> 8) & 255), UInt8((n >> 16) & 255), UInt8((n >> 24) & 255)] }
    private func comments(_ values: [String]) -> Data {
        var data = Data(little(0) + little(values.count))
        for value in values { let bytes = Array(value.utf8); data.append(contentsOf: little(bytes.count) + bytes) }
        return data
    }
    func testPlainTimedAndIgnoreOtherFields() throws {
        let block = comments(["ARTIST=Name", "LYRICS=Hello\nWorld", "SYNCEDLYRICS=[00:01.00]Hello"])
        let found = try EmbeddedFLACLyrics.parseComments(block)
        XCTAssertEqual(found.count, 2)
        XCTAssertFalse(found[0].result.isTimed)
        XCTAssertEqual(found[0].result.lines.first?.text, "Hello")
        XCTAssertTrue(found[1].result.isTimed)
    }
    func testCorruptLengthsAndTooManyComments() {
        XCTAssertThrowsError(try EmbeddedFLACLyrics.parseComments(Data([255, 255, 255, 127])))
        XCTAssertThrowsError(try EmbeddedFLACLyrics.parseComments(Data(little(0) + little(10_001))))
        XCTAssertThrowsError(try EmbeddedFLACLyrics.parseComments(Data(little(0) + little(1) + little(4) + [65])))
    }
    func testReadsFileAndSkipsOtherMetadata() throws {
        let c = comments(["LYRICS=Line one"])
        let size = c.count
        var data = Data([102, 76, 97, 67, 1, 0, 0, 3, 1, 2, 3])
        data.append(contentsOf: [0x84, UInt8((size >> 16) & 255), UInt8((size >> 8) & 255), UInt8(size & 255)])
        data.append(c)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".flac")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let found = try EmbeddedLyricsReader.read(url)
        XCTAssertEqual(found.first?.result.lines.first?.text, "Line one")
    }
    func testFLACBehindSupportedEmptyID3Header() throws {
        let c = comments(["LYRICS=From FLAC"])
        let n = c.count
        var data = Data([73, 68, 51, 3, 0, 0, 0, 0, 0, 0, 102, 76, 97, 67])
        data.append(contentsOf: [0x84, UInt8((n >> 16) & 255), UInt8((n >> 8) & 255), UInt8(n & 255)])
        data.append(c)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".flac")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(try EmbeddedLyricsReader.read(url).first?.result.lines.first?.text, "From FLAC")
    }
    func testCapCandidatesButValidateEntireBlock() throws {
        let block = comments((0..<12).map { "LYRICS=Line \($0)" })
        XCTAssertEqual(try EmbeddedFLACLyrics.parseComments(block).count, 8)
        var invalid = block
        invalid.removeLast()
        XCTAssertThrowsError(try EmbeddedFLACLyrics.parseComments(invalid))
    }
}
