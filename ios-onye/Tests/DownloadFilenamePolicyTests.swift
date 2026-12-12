import Foundation
import XCTest
@testable import Onye

final class DownloadFilenamePolicyTests: XCTestCase {
    private let id = UUID(uuidString: "12345678-1234-1234-1234-123456789012")!
    func testUnicodeNameFitsFilesystemByteLimit() throws {
        let name = try XCTUnwrap(DownloadFilenamePolicy.make(title: String(repeating: "🎵", count: 120), fileExtension: "FLAC", identifier: id))
        XCTAssertLessThanOrEqual(name.utf8.count, 255)
        XCTAssertTrue(name.hasSuffix("-12345678-1234-1234-1234-123456789012.flac"))
        XCTAssertTrue(ImportNamePolicy.choose(name, renameDuplicates: false, exists: { _ in false }) != nil)
    }
    func testUnsafeCharactersAreNotPathSeparatorsOrControls() throws {
        let name = try XCTUnwrap(DownloadFilenamePolicy.make(title: "../hello\\world:\ntrack", fileExtension: "mp3", identifier: id))
        XCTAssertFalse(name.contains("/"))
        XCTAssertFalse(name.contains("\\"))
        XCTAssertFalse(name.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) })
        XCTAssertNil(DownloadFilenamePolicy.make(title: "x", fileExtension: "../mp3", identifier: id))
    }
    func testLeadingDotCannotHideDownloadedTrack() throws {
        let name = try XCTUnwrap(DownloadFilenamePolicy.make(title: ".import-hidden", fileExtension: "mp3", identifier: id))
        XCTAssertFalse(name.hasPrefix("."))
    }
    func testEmptyTitleUsesFallbackAndIDsAreDifferent() throws {
        let first = try XCTUnwrap(DownloadFilenamePolicy.make(title: "  ", fileExtension: "m4a", identifier: id))
        let second = try XCTUnwrap(DownloadFilenamePolicy.make(title: "  ", fileExtension: "m4a", identifier: UUID()))
        XCTAssertTrue(first.hasPrefix("Bài hát-"))
        XCTAssertNotEqual(first, second)
    }
}
