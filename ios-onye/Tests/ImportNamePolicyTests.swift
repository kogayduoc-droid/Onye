import XCTest
@testable import Onye

final class ImportNamePolicyTests: XCTestCase {
    func testSkipOrRenameConflictingFiles() {
        let taken: Set<String> = ["song.mp3", "song (2).mp3"]
        XCTAssertNil(ImportNamePolicy.choose("song.mp3", renameDuplicates: false, exists: taken.contains))
        XCTAssertEqual(ImportNamePolicy.choose("song.mp3", renameDuplicates: true, exists: taken.contains), "song (3).mp3")
        XCTAssertEqual(ImportNamePolicy.choose("new.flac", renameDuplicates: true, exists: taken.contains), "new.flac")
    }
    func testLongUnicodeNamesRemainWithinByteLimit() {
        let name = String(repeating: "á", count: 124) + ".mp3"
        let candidate = ImportNamePolicy.choose(name, renameDuplicates: true, exists: { $0 == name })
        XCTAssertNotNil(candidate)
        XCTAssertLessThanOrEqual(candidate!.utf8.count, 255)
        XCTAssertTrue(candidate!.hasSuffix(" (2).mp3"))
    }
    func testInvalidNamesCannotEscapeDestination() {
        for name in ["", ".", "..", "../song.mp3", "a\\b.mp3", "a\nb.mp3"] {
            XCTAssertNil(ImportNamePolicy.choose(name, renameDuplicates: true, exists: { _ in false }))
        }
    }
}
