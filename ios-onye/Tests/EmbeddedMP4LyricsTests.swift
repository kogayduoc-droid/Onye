import XCTest
@testable import Onye

final class EmbeddedMP4LyricsTests: XCTestCase {
    private func be32(_ value: Int) -> [UInt8] {
        [UInt8((value >> 24) & 255), UInt8((value >> 16) & 255), UInt8((value >> 8) & 255), UInt8(value & 255)]
    }
    private func atom(_ name: [UInt8], _ body: Data) -> Data {
        Data(be32(body.count + 8) + name) + body
    }
    private func file(_ payload: String, kind: UInt8 = 1, quickTime: Bool = false) -> Data {
        let textData = kind == 2 ? (payload.data(using: .utf16BigEndian) ?? Data()) : Data(payload.utf8)
        let data = atom(Array("data".utf8), Data([0, 0, 0, kind, 0, 0, 0, 0]) + textData)
        let lyric = atom([0xa9, 0x6c, 0x79, 0x72], data)
        let list = atom(Array("ilst".utf8), lyric)
        let meta = atom(Array("meta".utf8), (quickTime ? Data() : Data([0, 0, 0, 0])) + list)
        let udta = atom(Array("udta".utf8), meta)
        let moov = atom(Array("moov".utf8), udta)
        return atom(Array("ftyp".utf8), Data([109, 52, 97, 32])) + moov
    }
    private func withFile(_ data: Data, body: (URL) throws -> Void) throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        try data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        try body(url)
    }
    func testPlainAndTimedLyrics() throws {
        try withFile(file("Hello\nWorld")) { url in
            let result = try XCTUnwrap(EmbeddedLyricsReader.read(url).first)
            XCTAssertFalse(result.result.isTimed)
            XCTAssertEqual(result.result.lines.first?.text, "Hello")
        }
        try withFile(file("[00:01.00]Hello", quickTime: true)) { url in
            XCTAssertTrue(try XCTUnwrap(EmbeddedLyricsReader.read(url).first).result.isTimed)
        }
    }
    func testUTF16Lyrics() throws {
        try withFile(file("Xin chào", kind: 2)) { url in
            XCTAssertEqual(try EmbeddedLyricsReader.read(url).first?.result.lines.first?.text, "Xin chào")
        }
    }
    func testUnsupportedDataTypeAndMalformedAtom() throws {
        try withFile(file("Hello", kind: 3)) { url in XCTAssertThrowsError(try EmbeddedLyricsReader.read(url)) }
        var data = atom(Array("ftyp".utf8), Data())
        data.append(contentsOf: [0, 0, 0, 100, 109, 111, 111, 118])
        try withFile(data) { url in XCTAssertThrowsError(try EmbeddedLyricsReader.read(url)) }
    }
}
