import XCTest
@testable import Onye

final class EmbeddedChunkedLyricsTests: XCTestCase {
    private func number(_ n: Int, little: Bool) -> [UInt8] {
        let bytes = [UInt8((n >> 24) & 255), UInt8((n >> 16) & 255), UInt8((n >> 8) & 255), UInt8(n & 255)]
        return little ? Array(bytes.reversed()) : bytes
    }
    private func chunk(_ name: String, _ body: Data, little: Bool) -> Data {
        Data(Array(name.utf8) + number(body.count, little: little)) + body + (body.count % 2 == 1 ? Data([0]) : Data())
    }
    private func tag() -> Data {
        let body: [UInt8] = [3, 101, 110, 103, 0] + Array("Hello".utf8)
        let frame = Data(Array("USLT".utf8) + number(body.count, little: false) + [0, 0] + body)
        return Data([73, 68, 51, 3, 0, 0, 0, 0, 0, UInt8(frame.count)]) + frame
    }
    private func container(little: Bool, id3: Data) -> Data {
        let type = little ? "WAVE" : "AIFF"
        let chunks = chunk(little ? "data" : "SSND", Data([1, 2, 3]), little: little) + chunk("ID3 ", id3, little: little)
        return Data(Array((little ? "RIFF" : "FORM").utf8) + number(4 + chunks.count, little: little) + Array(type.utf8)) + chunks
    }
    private func withFile(_ data: Data, _ body: (URL) throws -> Void) throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        try body(url)
    }
    func testWaveAndAIFFEmbeddedID3AfterOddChunk() throws {
        for little in [true, false] {
            try withFile(container(little: little, id3: tag())) { url in
                let candidate = try XCTUnwrap(EmbeddedLyricsReader.read(url).first)
                XCTAssertEqual(candidate.result.lines.first?.text, "Hello")
                XCTAssertTrue(candidate.label.hasPrefix(little ? "WAV" : "AIFF"))
            }
        }
    }
    func testTruncatedAndOversizedChunkAreRejected() throws {
        var broken = container(little: true, id3: tag())
        broken.removeLast()
        try withFile(broken) { url in XCTAssertThrowsError(try EmbeddedLyricsReader.read(url)) }
        let short = container(little: false, id3: Data([73, 68, 51]))
        try withFile(short) { url in XCTAssertThrowsError(try EmbeddedLyricsReader.read(url)) }
    }
}
