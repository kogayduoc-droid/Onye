import Foundation
import XCTest
@testable import Onye

final class LibrarySortTests: XCTestCase {
    private func key(_ id: String, _ title: String, _ artist: String? = nil, _ album: String? = nil) -> LibrarySortKey {
        LibrarySortKey(id: id, filename: id, title: title, artist: artist, album: album)
    }
    func testArtistSortPutsMissingLastAndUsesTitleAsTieBreak() {
        let items = [key("c", "C", nil), key("b", "B", "Artist"), key("a", "A", "Artist"), key("d", "D", "  ")]
        XCTAssertEqual(items.sorted { LibrarySortRules.less($0, $1, by: .artist) }.map(\.id), ["a", "b", "c", "d"])
    }
    func testAlbumAndNumericTitleOrdering() {
        let items = [key("b", "Song 10", "X", "First"), key("a", "Song 2", "X", "First"), key("c", "Song 1")]
        XCTAssertEqual(items.sorted { LibrarySortRules.less($0, $1, by: .album) }.map(\.id), ["a", "b", "c"])
    }
    func testEquivalentMetadataUsesIDAndComparisonIsIrreflexive() {
        let a = key("a", "Same", "Artist")
        let b = key("b", "Same", "Artist")
        XCTAssertTrue(LibrarySortRules.less(a, b, by: .artist))
        XCTAssertFalse(LibrarySortRules.less(b, a, by: .artist))
        XCTAssertFalse(LibrarySortRules.less(a, a, by: .artist))
    }
    func testNewestFileDateFirstMissingLastAndStableTie() {
        let early = LibrarySortKey(id: "a", filename: "a", title: "A", artist: nil, album: nil, createdAt: Date(timeIntervalSince1970: 1))
        let recent = LibrarySortKey(id: "b", filename: "b", title: "B", artist: nil, album: nil, createdAt: Date(timeIntervalSince1970: 2))
        let missing = key("c", "C")
        let same = LibrarySortKey(id: "d", filename: "d", title: "D", artist: nil, album: nil, createdAt: Date(timeIntervalSince1970: 2))
        XCTAssertEqual([missing, early, same, recent].sorted { LibrarySortRules.less($0, $1, by: .createdDate) }.map(\.id), ["b", "d", "a", "c"])
        XCTAssertFalse(LibrarySortRules.less(recent, recent, by: .createdDate))
    }
    func testSortByLocalPlayCountAndTitleTieBreak() {
        let less = LibrarySortKey(id: "a", filename: "a", title: "A", artist: nil, album: nil, playCount: 0)
        let more = LibrarySortKey(id: "b", filename: "b", title: "B", artist: nil, album: nil, playCount: 3)
        let tie = LibrarySortKey(id: "c", filename: "c", title: "C", artist: nil, album: nil, playCount: 3)
        XCTAssertTrue(LibrarySortRules.less(more, less, by: .mostPlayed))
        XCTAssertTrue(LibrarySortRules.less(less, more, by: .leastPlayed))
        XCTAssertTrue(LibrarySortRules.less(more, tie, by: .mostPlayed))
        XCTAssertFalse(LibrarySortRules.less(tie, more, by: .leastPlayed))
    }
    func testLastListenNewestFirstMissingLastAndStable() {
        let a = LibrarySortKey(id: "a", filename: "a", title: "A", artist: nil, album: nil, lastListenedAt: 10)
        let b = LibrarySortKey(id: "b", filename: "b", title: "B", artist: nil, album: nil, lastListenedAt: 20)
        let c = key("c", "C")
        let invalid = LibrarySortKey(id: "d", filename: "d", title: "D", artist: nil, album: nil, lastListenedAt: .infinity)
        XCTAssertEqual([c, a, invalid, b].sorted { LibrarySortRules.less($0, $1, by: .lastListened) }.map(\.id), ["b", "a", "c", "d"])
        XCTAssertFalse(LibrarySortRules.less(a, a, by: .lastListened))
    }
}
