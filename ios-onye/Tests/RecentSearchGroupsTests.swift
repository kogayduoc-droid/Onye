import XCTest
@testable import Onye

final class RecentSearchGroupsTests: XCTestCase {
    func testRequiresQueryAndCurrentGroup() throws {
        let artist = RecentSearchGroup.artist(.known("Artist"))
        XCTAssertNil(RecentSearchGroups.record(artist, query: " \n", available: [artist], existing: []))
        XCTAssertNil(RecentSearchGroups.record(artist, query: "a", available: [], existing: []))
        XCTAssertEqual(try XCTUnwrap(RecentSearchGroups.record(artist, query: "a", available: [artist], existing: [])), [artist])
    }
    func testKindsAndUnknownMetadataRemainDistinct() throws {
        let unknown = RecentSearchGroup.artist(.unknown)
        let literal = RecentSearchGroup.artist(.known("Nghệ sĩ không rõ"))
        let album = RecentSearchGroup.album(AlbumGroupKey(name: "Nghệ sĩ không rõ", artist: nil))
        let playlist = RecentSearchGroup.playlist(UUID())
        let entries = [unknown, literal, album, playlist]
        XCTAssertTrue(RecentSearchGroups.valid(entries))
        let next = try XCTUnwrap(RecentSearchGroups.record(unknown, query: "nghe", available: [unknown], existing: entries))
        XCTAssertEqual(next, entries)
        let promoted = try XCTUnwrap(RecentSearchGroups.record(album, query: "nghe", available: [album], existing: entries))
        XCTAssertEqual(promoted, [album, unknown, literal, playlist])
    }
    func testNewestFirstCapAndExactClear() throws {
        let entries = (0..<30).map { RecentSearchGroup.artist(.known("Artist \($0)")) }
        let added = RecentSearchGroup.album(AlbumGroupKey(name: "Album", artist: "Artist"))
        let updated = try XCTUnwrap(RecentSearchGroups.record(added, query: "x", available: [added], existing: entries))
        XCTAssertEqual(updated.count, 30)
        XCTAssertEqual(updated.first, added)
        XCTAssertFalse(updated.contains(entries[29]))
        XCTAssertEqual(RecentSearchGroups.clearing(expected: updated, current: updated), [])
        XCTAssertNil(RecentSearchGroups.clearing(expected: entries, current: updated))
    }
    func testInvalidKeysOrCorruptExistingAreRejected() {
        let valid = RecentSearchGroup.artist(.known("A"))
        let empty = RecentSearchGroup.artist(.known(""))
        let oversized = RecentSearchGroup.album(AlbumGroupKey(name: String(repeating: "x", count: 2_001), artist: nil))
        XCTAssertFalse(RecentSearchGroups.valid([empty]))
        XCTAssertFalse(RecentSearchGroups.valid([oversized]))
        XCTAssertFalse(RecentSearchGroups.valid([valid, valid]))
        XCTAssertNil(RecentSearchGroups.record(valid, query: "x", available: [valid], existing: [valid, valid]))
    }
}
