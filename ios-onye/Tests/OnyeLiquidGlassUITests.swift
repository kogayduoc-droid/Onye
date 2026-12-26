import XCTest
@testable import Onye

final class OnyeLiquidGlassUITests: XCTestCase {
    func testAudioFormatBadgeNormalization() {
        XCTAssertEqual(AudioFormatBadge.normalized("flac"), "FLAC")
        XCTAssertEqual(AudioFormatBadge.normalized(".m4a"), "AAC")
        XCTAssertEqual(AudioFormatBadge.normalized("opus"), "OPUS")
        XCTAssertEqual(AudioFormatBadge.normalized("mp3"), "MP3")
        XCTAssertNil(AudioFormatBadge.normalized("   "))
    }

    func testArtworkColorFallbackWhenNil() {
        XCTAssertEqual(ArtworkColorExtractor.averageRGB(from: nil), ArtworkRGB.fallback)
    }

    func testArcSeekGeometryEndpointsAndReduceMotion() {
        let start = CGPoint(x: 20, y: 10)
        let control = CGPoint(x: 120, y: 50)
        let end = CGPoint(x: 220, y: 10)

        XCTAssertEqual(ArcSeekGeometry.point(t: 0, start: start, control: control, end: end), start)
        XCTAssertEqual(ArcSeekGeometry.point(t: 1, start: start, control: control, end: end), end)
        let mid = ArcSeekGeometry.point(t: 0.5, start: start, control: control, end: end)
        XCTAssertEqual(mid.x, 120, accuracy: 0.01)
        XCTAssertEqual(mid.y, 30, accuracy: 0.01)

        XCTAssertEqual(ArcSeekGeometry.progress(for: 120, startX: 20, endX: 220), 0.5, accuracy: 0.001)
        XCTAssertEqual(ArcSeekGeometry.progress(for: -50, startX: 20, endX: 220), 0.0, accuracy: 0.001)
        XCTAssertEqual(ArcSeekGeometry.progress(for: 500, startX: 20, endX: 220), 1.0, accuracy: 0.001)

        XCTAssertEqual(ArcSeekGeometry.vinylDegrees(position: 10, reduceMotion: true), 0)
        XCTAssertEqual(ArcSeekGeometry.vinylDegrees(position: 10, reduceMotion: false), 180, accuracy: 0.01)
    }

    func testSavedLyricsLoaderSupportsLRCAndPlainText() {
        let suiteName = "onye.test.lyrics.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let lrcTrack = "song_lrc.flac"
        defaults.set("[00:05.00]Line one\n[00:10.00]Line two", forKey: SavedLyricsLoader.storageKey(lrcTrack))
        _ = SavedLyricsLoader.saveOffset(0.5, trackID: lrcTrack, defaults: defaults)
        let lrcSnap = SavedLyricsLoader.load(trackID: lrcTrack, defaults: defaults)
        XCTAssertTrue(lrcSnap.isTimed)
        XCTAssertEqual(lrcSnap.lines.count, 2)
        XCTAssertEqual(lrcSnap.timingOffset, 0.5, accuracy: 0.001)

        let txtTrack = "song_txt.mp3"
        defaults.set(LyricsImport.plainMarker + "Plain line A\nPlain line B", forKey: SavedLyricsLoader.storageKey(txtTrack))
        let txtSnap = SavedLyricsLoader.load(trackID: txtTrack, defaults: defaults)
        XCTAssertFalse(txtSnap.isTimed)
        XCTAssertEqual(txtSnap.lines.count, 2)

        XCTAssertEqual(SavedLyricsLoader.clampedSeekTarget(lineTime: 10, offset: 0.5, duration: 120) ?? -1, 9.5, accuracy: 0.001)
        XCTAssertNil(SavedLyricsLoader.clampedSeekTarget(lineTime: 10, offset: 0, duration: 0))
    }

    func testHomeTabRulesFilterAmbiguousIDsAndCapSearch() {
        let a = Track(url: URL(fileURLWithPath: "/tmp/a.flac"))
        let b = Track(url: URL(fileURLWithPath: "/tmp/b.mp3"))
        let dup1 = Track(url: URL(fileURLWithPath: "/tmp/dup.mp3"))
        let dup2 = Track(url: URL(fileURLWithPath: "/tmp/sub/dup.mp3"))

        let ranked = HomeTabRules.mostPlayed(tracks: [a, b, dup1, dup2], playCounts: ["a.flac": 5, "b.mp3": 12, "dup.mp3": 99])
        XCTAssertEqual(ranked.map(\.track.id), ["b.mp3", "a.flac"])

        let gacha = HomeTabRules.spinGacha(tracks: [a, b], excludingID: a.id)
        XCTAssertEqual(gacha?.id, b.id)

        let capped = SearchTabRules.cappedTracks([a, b, dup1], limit: 2)
        XCTAssertEqual(capped.visible.count, 2)
        XCTAssertEqual(capped.hiddenCount, 1)
    }
}
