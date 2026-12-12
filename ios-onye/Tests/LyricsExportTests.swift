import Foundation
import XCTest
@testable import Onye

final class LyricsExportTests: XCTestCase {
    func testExportLRCAndPlainWithoutInternalMarker() throws {
        let lrc = try XCTUnwrap(LyricsExport.prepare(raw: "[00:01.00]Hello", title: "Song"))
        XCTAssertEqual(lrc.filename, "Song.lrc")
        XCTAssertEqual(String(data: lrc.data, encoding: .utf8), "[00:01.00]Hello")
        let plain = try XCTUnwrap(LyricsExport.prepare(raw: LyricsImport.plainMarker + "Hello\nworld", title: "Song"))
        XCTAssertEqual(plain.filename, "Song.txt")
        XCTAssertEqual(String(data: plain.data, encoding: .utf8), "Hello\nworld")
    }
    func testUnsafeNameAndInvalidLyrics() throws {
        let payload = try XCTUnwrap(LyricsExport.prepare(raw: "[00:01]Hello", title: "../" + String(repeating: "🎵", count: 120)))
        XCTAssertFalse(payload.filename.hasPrefix("."))
        XCTAssertFalse(payload.filename.contains("/"))
        XCTAssertLessThan(payload.filename.utf8.count, 255)
        XCTAssertNil(LyricsExport.prepare(raw: "not LRC", title: "Song"))
        XCTAssertNil(LyricsExport.prepare(raw: LyricsImport.plainMarker + " ", title: "Song"))
    }
}
