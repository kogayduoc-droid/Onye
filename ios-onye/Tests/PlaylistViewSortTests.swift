import Foundation
import XCTest
@testable import Onye

final class PlaylistViewSortTests: XCTestCase {
    private func key(_ id: String, _ title: String, _ artist: String? = nil, count: Int = 0) -> LibrarySortKey {
        LibrarySortKey(id: id, filename: id, title: title, artist: artist, album: nil, playCount: count)
    }
    func testCustomKeepsSourceOrderEvenWhenReversed() {
        let keys = [key("b", "B"), key("a", "A")]
        XCTAssertEqual(PlaylistViewSortRules.sorted(keys, order: .custom, reversed: true), ["b", "a"])
    }
    func testTitleAndReverseAreDeterministic() {
        let keys = [key("b", "Same"), key("c", "Other"), key("a", "Same")]
        XCTAssertEqual(PlaylistViewSortRules.sorted(keys, order: .title, reversed: false), ["c", "a", "b"])
        XCTAssertEqual(PlaylistViewSortRules.sorted(keys, order: .title, reversed: true), ["b", "a", "c"])
        XCTAssertEqual(keys.map(\.id), ["b", "c", "a"])
    }
    func testArtistMissingAndCounts() {
        let keys = [key("a", "A"), key("b", "B", "Artist", count: 4)]
        XCTAssertEqual(PlaylistViewSortRules.sorted(keys, order: .artist, reversed: false), ["b", "a"])
        XCTAssertEqual(PlaylistViewSortRules.sorted(keys, order: .artist, reversed: true), ["a", "b"])
        XCTAssertEqual(PlaylistViewSortRules.sorted(keys, order: .plays, reversed: false), ["b", "a"])
    }
    func testDragOnlyWhenCustomUnlockedAndUnfiltered() {
        XCTAssertTrue(PlaylistViewSortRules.canDrag(locked: false, searching: false, order: .custom))
        XCTAssertFalse(PlaylistViewSortRules.canDrag(locked: false, searching: false, order: .title))
        XCTAssertFalse(PlaylistViewSortRules.canDrag(locked: false, searching: true, order: .custom))
        XCTAssertFalse(PlaylistViewSortRules.canDrag(locked: true, searching: false, order: .custom))
    }
    func testPersistedSortFallsBackSafely() {
        for value in PlaylistViewSort.allCases {
            XCTAssertEqual(PlaylistViewSort.selection(value.rawValue), value)
        }
        XCTAssertEqual(PlaylistViewSort.selection("unexpected"), .custom)
        XCTAssertEqual(PlaylistViewSort.selection(""), .custom)
    }

}
