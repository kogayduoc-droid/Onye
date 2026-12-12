import XCTest
@testable import Onye

final class BatchTrackOverridesTests: XCTestCase {
    func testSetPreservesOtherFieldsAndCounts() throws {
        let old = TrackOverride(title: "Title", artist: "Old", album: "Album", genre: nil)
        let plan = try XCTUnwrap(BatchTrackOverrides.plan(existing: ["a": old], candidates: ["a", "b", "a", "missing"],
                                                          available: ["a", "b"], field: .artist, operation: .set(" New ")))
        XCTAssertEqual(plan.values["a"]?.title, "Title")
        XCTAssertEqual(plan.values["a"]?.album, "Album")
        XCTAssertEqual(plan.values["a"]?.artist, "New")
        XCTAssertEqual(plan.values["b"]?.artist, "New")
        XCTAssertEqual(plan.changed, 2)
        XCTAssertEqual(plan.unchanged, 1)
        XCTAssertEqual(plan.unavailable, 1)
    }
    func testClearRemovesEmptyEntryAndRespectsLimit() throws {
        let plan = try XCTUnwrap(BatchTrackOverrides.plan(existing: ["a": TrackOverride(genre: "Pop")], candidates: ["a", "b"],
                                                          available: ["a", "b"], field: .genre, operation: .clear, limit: 1))
        XCTAssertTrue(plan.values.isEmpty)
        XCTAssertEqual(plan.changed, 1)
        XCTAssertEqual(plan.unchanged, 1)
        let full = try XCTUnwrap(BatchTrackOverrides.plan(existing: ["a": TrackOverride(genre: "Pop")], candidates: ["b", "a"],
                                                          available: ["a", "b"], field: .artist, operation: .set("Singer"), limit: 1))
        XCTAssertEqual(full.changed, 1)
        XCTAssertEqual(full.overLimit, 1)
        XCTAssertNil(full.values["b"])
    }
    func testRejectInvalidInputs() {
        XCTAssertNil(BatchTrackOverrides.plan(existing: [:], candidates: ["a"], available: ["a"], field: .genre, operation: .set(" ")))
        XCTAssertNil(BatchTrackOverrides.plan(existing: [:], candidates: ["a"], available: ["a"], field: .genre, operation: .set("bad\u{0001}")))
    }
    func testAlbumArtistAndDiscNumberPreserveOtherValues() throws {
        let source = ["a": TrackOverride(title: "Song", albumArtist: "Old", trackNumber: 3, discNumber: 1)]
        let artist = try XCTUnwrap(BatchTrackOverrides.plan(existing: source, candidates: ["a", "b"], available: ["a", "b"], field: .albumArtist, operation: .set(" Various ")))
        XCTAssertEqual(artist.values["a"]?.albumArtist, "Various")
        XCTAssertEqual(artist.values["a"]?.trackNumber, 3)
        let disc = try XCTUnwrap(BatchTrackOverrides.plan(existing: artist.values, candidates: ["a", "b"], available: ["a", "b"], field: .discNumber, operation: .set("2")))
        XCTAssertEqual(disc.values["a"]?.discNumber, 2)
        XCTAssertEqual(disc.values["a"]?.trackNumber, 3)
        XCTAssertEqual(disc.values["b"]?.discNumber, 2)
        let cleared = try XCTUnwrap(BatchTrackOverrides.plan(existing: disc.values, candidates: ["a"], available: ["a"], field: .discNumber, operation: .clear))
        XCTAssertNil(cleared.values["a"]?.discNumber)
        XCTAssertEqual(cleared.values["a"]?.albumArtist, "Various")
        XCTAssertNil(BatchTrackOverrides.plan(existing: [:], candidates: ["a"], available: ["a"], field: .discNumber, operation: .set("0")))
        XCTAssertNil(BatchTrackOverrides.plan(existing: [:], candidates: ["a"], available: ["a"], field: .discNumber, operation: .set("1/2")))
    }
    func testBatchReplayGainPreservesOtherOverridesAndUndo() throws {
        let before = ["a": TrackOverride(title: "Song", replayGain: ReplayGainOverride(trackGain: -3, albumPeak: 1.2))]
        let plan = try XCTUnwrap(BatchTrackOverrides.plan(existing: before, candidates: ["a", "b"], available: ["a", "b"], field: .albumGain, operation: .set(" -8.5 dB ")))
        XCTAssertEqual(plan.changed, 2)
        XCTAssertEqual(plan.values["a"]?.title, "Song")
        XCTAssertEqual(plan.values["a"]?.replayGain?.trackGain, -3)
        XCTAssertEqual(plan.values["a"]?.replayGain?.albumPeak, 1.2)
        XCTAssertEqual(plan.values["a"]?.replayGain?.albumGain, -8.5)
        XCTAssertEqual(plan.values["b"]?.replayGain?.albumGain, -8.5)
        let undo = try XCTUnwrap(BatchOverrideUndo.capture(ids: ["a", "b"], before: before, after: plan.values))
        let restored = undo.plan(current: plan.values, available: ["a", "b"])
        XCTAssertEqual(restored.values, before)
        let cleared = try XCTUnwrap(BatchTrackOverrides.plan(existing: plan.values, candidates: ["b"], available: ["b"], field: .albumGain, operation: .clear))
        XCTAssertNil(cleared.values["b"])
    }
    func testBatchReplayGainRejectsInvalidAndClearsOnlyOneField() throws {
        XCTAssertNil(BatchTrackOverrides.plan(existing: [:], candidates: ["a"], available: ["a"], field: .trackGain, operation: .set("-61")))
        XCTAssertNil(BatchTrackOverrides.plan(existing: [:], candidates: ["a"], available: ["a"], field: .albumPeak, operation: .set("0")))
        let old = TrackOverride(replayGain: ReplayGainOverride(trackGain: -5, trackPeak: 1.1))
        let plan = try XCTUnwrap(BatchTrackOverrides.plan(existing: ["a": old], candidates: ["a"], available: ["a"], field: .trackGain, operation: .clear))
        XCTAssertNil(plan.values["a"]?.replayGain?.trackGain)
        XCTAssertEqual(plan.values["a"]?.replayGain?.trackPeak, 1.1)
    }
}
