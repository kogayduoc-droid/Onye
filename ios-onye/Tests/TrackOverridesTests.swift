import Foundation
import XCTest
@testable import Onye

final class TrackOverridesTests: XCTestCase {
    func testCleaningAndValidation() {
        XCTAssertNil(TrackOverride.cleaned(" \n "))
        XCTAssertEqual(TrackOverride.cleaned("  Bài hát  "), "Bài hát")
        XCTAssertTrue(TrackOverride(title: "Bài", artist: nil, album: nil, genre: nil).isValid)
        XCTAssertFalse(TrackOverride(title: "a\nb", artist: nil, album: nil, genre: nil).isValid)
        XCTAssertFalse(TrackOverride(title: String(repeating: "a", count: 301), artist: nil, album: nil, genre: nil).isValid)
        XCTAssertFalse(TrackOverride(title: nil, artist: nil, album: nil, genre: nil).hasValues)
    }
    func testOldBackupWithoutOverridesDecodes() throws {
        let json = #"{"version":1,"playlists":[],"favorites":[],"recentIDs":[],"offlineInfo":{},"lyrics":{},"lyricOffsets":{}}"#
        let backup = try JSONDecoder().decode(LibraryBackup.self, from: Data(json.utf8))
        XCTAssertNil(backup.trackOverrides)
        XCTAssertTrue(backup.isValid())
    }
    func testBackupRejectsInvalidOverride() {
        let bad = TrackOverride(title: String(repeating: "x", count: 301), artist: nil, album: nil, genre: nil)
        let backup = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:], trackOverrides: ["song.mp3": bad])
        XCTAssertFalse(backup.isValid())
    }
    func testNumberValidationAndAlbumFields() {
        XCTAssertEqual(TrackOverride.number(" 4 "), 4)
        XCTAssertEqual(TrackOverride.number("9999"), 9999)
        for value in ["", "0", "10000", "-1", "1/12", "2.5", "１２"] { XCTAssertNil(TrackOverride.number(value)) }
        XCTAssertTrue(TrackOverride(albumArtist: "Various Artists", trackNumber: 1, discNumber: 2).isValid)
        XCTAssertTrue(TrackOverride(trackNumber: 1).hasValues)
        XCTAssertFalse(TrackOverride(trackNumber: 0).isValid)
        XCTAssertFalse(TrackOverride(discNumber: 10_000).isValid)
    }
    func testOldOverridesDecodeAndNewOverridesRoundTrip() throws {
        let old = try JSONDecoder().decode(TrackOverride.self, from: Data(#"{"title":"Song","artist":"Artist"}"#.utf8))
        XCTAssertNil(old.albumArtist)
        XCTAssertNil(old.trackNumber)
        let value = TrackOverride(title: "Song", albumArtist: "Various", trackNumber: 4, discNumber: 2)
        XCTAssertEqual(try JSONDecoder().decode(TrackOverride.self, from: JSONEncoder().encode(value)), value)
    }
}
