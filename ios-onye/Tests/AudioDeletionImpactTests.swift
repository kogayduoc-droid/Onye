import XCTest
@testable import Onye

final class AudioDeletionImpactTests: XCTestCase {
    func testCountsPlaylistAndNamedSessionReferencesWithoutChangingThem() throws {
        let playlists = [LocalPlaylist(id: UUID(), name: "One", trackIDs: ["song.mp3", "other.mp3"]),
                         LocalPlaylist(id: UUID(), name: "Two", trackIDs: ["other.mp3"])]
        let snapshot = PlaybackSnapshot(currentID: "song.mp3", queueIDs: ["song.mp3"], position: 5, shuffle: false, repeatMode: 0)
        let sessions = [NamedPlaybackSession(id: UUID(), name: "Saved", savedAt: 1, snapshot: snapshot)]
        let impact = try XCTUnwrap(AudioDeletionImpactPolicy.capture(id: "song.mp3", playlists: playlists, sessions: sessions,
            favorites: ["song.mp3"], bookmarks: ["song.mp3": 5], hasLyrics: true, hasOverrides: false))
        XCTAssertEqual(impact.playlists, 1)
        XCTAssertEqual(impact.namedSessions, 1)
        XCTAssertTrue(impact.favorite)
        XCTAssertTrue(impact.bookmark)
        XCTAssertTrue(impact.lyrics)
        XCTAssertFalse(impact.overrides)
        XCTAssertEqual(playlists[0].trackIDs, ["song.mp3", "other.mp3"])
    }
    func testChangedOrUnavailableSummaryRejectsFullDeletion() {
        let original = AudioDeletionImpact(playlists: 1, namedSessions: 0, favorite: true, bookmark: false, lyrics: false, overrides: false)
        let changed = AudioDeletionImpact(playlists: 2, namedSessions: 0, favorite: true, bookmark: false, lyrics: false, overrides: false)
        XCTAssertTrue(AudioDeletionImpactPolicy.summaryStillMatches(original, original))
        XCTAssertFalse(AudioDeletionImpactPolicy.summaryStillMatches(original, changed))
        XCTAssertFalse(AudioDeletionImpactPolicy.summaryStillMatches(original, nil))
        XCTAssertFalse(AudioDeletionImpactPolicy.summaryStillMatches(nil, nil))
    }
    func testOversizeRefusesPartialCount() {
        let playlist = LocalPlaylist(id: UUID(), name: "Large", trackIDs: Array(repeating: "x", count: AudioDeletionImpactPolicy.maximumReferences + 1))
        XCTAssertNil(AudioDeletionImpactPolicy.capture(id: "x", playlists: [playlist], sessions: [], favorites: [], bookmarks: [:], hasLyrics: false, hasOverrides: false))
        XCTAssertTrue(AudioDeletionImpactPolicy.description(nil).contains("Không thể"))
    }
}
