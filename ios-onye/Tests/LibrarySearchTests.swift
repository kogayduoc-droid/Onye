import XCTest
@testable import Onye

final class LibrarySearchTests: XCTestCase {
    func testVietnameseWithoutAccentsAndUppercase() {
        let needle = LibrarySearch.normalized("  da nang  ")
        XCTAssertTrue(LibrarySearch.matches(needle: needle, fields: ["ĐÀ NẴNG", "Other"]))
        XCTAssertTrue(LibrarySearch.matches(needle: LibrarySearch.normalized("bai hat"), fields: ["Bài hát mùa hè"]))
        XCTAssertFalse(LibrarySearch.matches(needle: LibrarySearch.normalized("hanoi"), fields: ["Đà Nẵng"]))
    }
    func testEmptySearchAndMultipleFields() {
        XCTAssertTrue(LibrarySearch.matches(needle: LibrarySearch.normalized("  "), fields: []))
        XCTAssertTrue(LibrarySearch.matches(needle: LibrarySearch.normalized("nghe si"), fields: ["Title", "Nghệ sĩ"]))
        XCTAssertFalse(LibrarySearch.matches(needle: LibrarySearch.normalized("artist"), fields: []))
    }
    func testTrackSearchCoversGenreAndFilenameWithoutRequiringEither() {
        func match(_ query: String, genre: String? = "Nhạc đỏ", filename: String? = "Ban-thu.MP3") -> Bool {
            LibrarySearch.matchesTrack(needle: LibrarySearch.normalized(query), title: "Khác", artist: "Một người", album: "Album", genre: genre, filename: filename)
        }
        XCTAssertTrue(match("nhac do"))
        XCTAssertTrue(match("ban-thu.mp3"))
        XCTAssertFalse(match("ban-thu", filename: nil))
        XCTAssertFalse(match("nhac do", genre: nil))
        XCTAssertTrue(match("", genre: nil, filename: nil))
    }
}
