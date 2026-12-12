import Foundation
import XCTest
@testable import Onye

final class PlaybackPreferencesBackupTests: XCTestCase {
    private func preferences(volume: Int = 50, speed: Float = 1, pitch: String = "system", jump: Int = 15, gain: String = "off", sort: String = "filename") -> PlaybackPreferencesBackup {
        PlaybackPreferencesBackup(speed: speed, pitchMode: pitch, jumpSeconds: jump, replayGainMode: gain, volumePercent: volume, sleepFade: false, lyricAutoFollow: true, lyricWordHighlight: true, librarySort: sort)
    }
    func testValidationRejectsInvalidAndUnknownValues() {
        XCTAssertTrue(preferences().isValid)
        XCTAssertFalse(preferences(volume: 101).isValid)
        XCTAssertFalse(preferences(volume: -1).isValid)
        XCTAssertFalse(preferences(speed: 3).isValid)
        XCTAssertFalse(preferences(speed: .nan).isValid)
        XCTAssertFalse(preferences(pitch: "unknown").isValid)
        XCTAssertFalse(preferences(jump: 9).isValid)
        XCTAssertFalse(preferences(gain: "unknown").isValid)
        XCTAssertFalse(preferences(sort: "unknown").isValid)
    }
    func testBackupRoundTripAndLegacyOptionalField() throws {
        let prefs = preferences()
        let value = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:], playbackPreferences: prefs)
        XCTAssertTrue(value.isValid())
        XCTAssertEqual(try JSONDecoder().decode(LibraryBackup.self, from: JSONEncoder().encode(value)).playbackPreferences, prefs)
        var invalid = value
        invalid.playbackPreferences = preferences(volume: 101)
        XCTAssertFalse(invalid.isValid())
        let old = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:])
        XCTAssertNil(try JSONDecoder().decode(LibraryBackup.self, from: JSONEncoder().encode(old)).playbackPreferences)
    }
}
