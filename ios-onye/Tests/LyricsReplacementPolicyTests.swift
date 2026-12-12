import XCTest
@testable import Onye

final class LyricsReplacementPolicyTests: XCTestCase {
    func testOnlyAppliesWhenTrackAndOriginalMatch() {
        XCTAssertTrue(LyricsReplacementPolicy.canApply(expectedTrack: "a", currentTrack: "a", original: nil, current: nil))
        XCTAssertTrue(LyricsReplacementPolicy.canApply(expectedTrack: "a", currentTrack: "a", original: "old", current: "old"))
        XCTAssertFalse(LyricsReplacementPolicy.canApply(expectedTrack: "a", currentTrack: "b", original: "old", current: "old"))
        XCTAssertFalse(LyricsReplacementPolicy.canApply(expectedTrack: "a", currentTrack: "a", original: "old", current: "new"))
        XCTAssertFalse(LyricsReplacementPolicy.canApply(expectedTrack: "a", currentTrack: "a", original: nil, current: "new"))
        XCTAssertFalse(LyricsReplacementPolicy.canApply(expectedTrack: "a", currentTrack: nil, original: nil, current: nil))
        XCTAssertFalse(LyricsReplacementPolicy.canApply(expectedTrack: "", currentTrack: "", original: nil, current: nil))
    }
}
