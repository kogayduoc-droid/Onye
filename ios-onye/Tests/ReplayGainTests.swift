import Foundation
import XCTest
@testable import Onye

final class ReplayGainTests: XCTestCase {
    func testTagParsingAndBounds() {
        XCTAssertEqual(ReplayGainTags.gain(" -6.0 dB "), -6)
        XCTAssertEqual(ReplayGainTags.peak("1.25"), 1.25)
        XCTAssertNil(ReplayGainTags.gain("nan"))
        XCTAssertNil(ReplayGainTags.gain("-6 dB extra"))
        XCTAssertNil(ReplayGainTags.gain("-100 dB"))
        XCTAssertNil(ReplayGainTags.peak("0"))
        XCTAssertNil(ReplayGainTags.peak("infinity"))
        var tags = ReplayGainTags()
        tags.accept(identifier: "vorbis/REPLAYGAIN_TRACK_GAIN", value: "-6 dB")
        tags.accept(identifier: "vorbis/REPLAYGAIN_TRACK_GAIN", value: "broken")
        XCTAssertEqual(tags.trackGain, -6)
    }
    func testModeAndPeakClampNeverBoost() {
        let tags = ReplayGainTags(trackGain: -6, trackPeak: 1, albumGain: 3, albumPeak: 2)
        XCTAssertEqual(tags.multiplier(mode: .off), 1)
        XCTAssertEqual(tags.multiplier(mode: .track), Float(pow(10.0, -6.0 / 20)), accuracy: 0.0001)
        XCTAssertEqual(tags.multiplier(mode: .album), 0.5, accuracy: 0.0001)
        XCTAssertEqual(ReplayGainTags(trackGain: 10).multiplier(mode: .track), 1)
        XCTAssertEqual(ReplayGainTags().multiplier(mode: .track), 1)
    }
    func testFallbackUsesMatchingPeak() {
        let tags = ReplayGainTags(trackGain: nil, trackPeak: 2, albumGain: -6, albumPeak: 1)
        XCTAssertEqual(tags.multiplier(mode: .track), Float(pow(10.0, -6.0 / 20)), accuracy: 0.0001)
        XCTAssertEqual(ReplayGainMode.stored("unknown"), .off)
    }
    func testOverrideMergesIndividualFields() {
        let tags = ReplayGainTags(trackGain: -4, trackPeak: 1.2, albumGain: -7, albumPeak: 1)
        let custom = ReplayGainOverride(trackGain: -8, albumPeak: 0.9)
        XCTAssertTrue(custom.isValid)
        XCTAssertTrue(custom.hasValues)
        let merged = custom.applied(to: tags)
        XCTAssertEqual(merged.trackGain, -8)
        XCTAssertEqual(merged.trackPeak, 1.2)
        XCTAssertEqual(merged.albumGain, -7)
        XCTAssertEqual(merged.albumPeak, 0.9)
        XCTAssertFalse(ReplayGainOverride(trackPeak: 0).isValid)
        XCTAssertFalse(ReplayGainOverride(trackGain: .nan).isValid)
        XCTAssertFalse(ReplayGainOverride().hasValues)
    }
    func testOverrideBackupRoundTripAndValidation() throws {
        let custom = TrackOverride(title: "Song", replayGain: ReplayGainOverride(trackGain: -8, trackPeak: 1.1))
        let backup = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:], trackOverrides: ["a.mp3": custom])
        XCTAssertTrue(backup.isValid())
        let restored = try JSONDecoder().decode(LibraryBackup.self, from: JSONEncoder().encode(backup))
        XCTAssertEqual(restored.trackOverrides?["a.mp3"]?.replayGain?.trackGain, -8)
        let invalid = TrackOverride(replayGain: ReplayGainOverride(albumPeak: -1))
        XCTAssertFalse(invalid.isValid)
        let old = try JSONDecoder().decode(TrackOverride.self, from: Data(#"{"title":"Old"}"#.utf8))
        XCTAssertNil(old.replayGain)
    }
}

extension ReplayGainTests {
    func testSessionSnapshotDoesNotChangeUntilRecaptured() {
        var snapshot = PlaybackGainSnapshot()
        let original = ReplayGainTags(trackGain: -12, trackPeak: 1)
        snapshot.capture(source: original, custom: nil)
        let before = snapshot.tags.multiplier(mode: .track)
        let laterMetadata = ReplayGainTags(trackGain: 0, trackPeak: 1)
        XCTAssertEqual(snapshot.tags.multiplier(mode: .track), before)
        snapshot.capture(source: laterMetadata, custom: ReplayGainOverride(trackGain: -6))
        XCTAssertEqual(snapshot.tags.multiplier(mode: .track), Float(pow(10.0, -6.0 / 20)), accuracy: 0.0001)
        snapshot.capture(source: laterMetadata, custom: nil)
        XCTAssertEqual(snapshot.tags.multiplier(mode: .track), 1)
    }
}
