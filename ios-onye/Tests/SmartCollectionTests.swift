import XCTest
@testable import Onye

final class SmartCollectionTests: XCTestCase {
    let now = 100 * 86_400.0
    func testCountsAndTimeAreIndependent() {
        XCTAssertTrue(SmartCollectionRules.matches(rule: .never, count: 0, lastListen: nil, now: now))
        XCTAssertTrue(SmartCollectionRules.matches(rule: .heard, count: 3, lastListen: nil, now: now))
        XCTAssertTrue(SmartCollectionRules.matches(rule: .notRecent30, count: 3, lastListen: nil, now: now))
        XCTAssertFalse(SmartCollectionRules.matches(rule: .recent7, count: 3, lastListen: nil, now: now))
    }
    func testInclusiveBoundaryAndInvalidTimestamps() {
        let boundary = now - 7 * 86_400
        XCTAssertTrue(SmartCollectionRules.matches(rule: .recent7, count: 1, lastListen: boundary, now: now))
        XCTAssertFalse(SmartCollectionRules.matches(rule: .recent7, count: 1, lastListen: boundary - 1, now: now))
        XCTAssertFalse(SmartCollectionRules.matches(rule: .notRecent30, count: 1, lastListen: now - 30 * 86_400, now: now))
        XCTAssertTrue(SmartCollectionRules.matches(rule: .notRecent30, count: 1, lastListen: .infinity, now: now))
        XCTAssertFalse(SmartCollectionRules.matches(rule: .recent30, count: 1, lastListen: now + 1, now: now))
        XCTAssertFalse(SmartCollectionRules.matches(rule: .all, count: 0, lastListen: nil, now: .nan))
    }
    func testMetadataFieldsCombineAndIgnoreAccents() {
        let artist = LibrarySearch.normalized("da nang")
        let album = LibrarySearch.normalized("mua he")
        let genre = LibrarySearch.normalized("nhac do")
        XCTAssertTrue(SmartCollectionRules.matchesMetadata(artist: "Đà Nẵng", album: "Mùa hè", genre: "Nhạc đỏ", artistNeedle: artist, albumNeedle: album, genreNeedle: genre))
        XCTAssertFalse(SmartCollectionRules.matchesMetadata(artist: "Đà Nẵng", album: "Mùa hè", genre: nil, artistNeedle: artist, albumNeedle: album, genreNeedle: genre))
        XCTAssertTrue(SmartCollectionRules.matchesMetadata(artist: nil, album: nil, genre: nil, artistNeedle: "", albumNeedle: "", genreNeedle: ""))
    }

}

final class SavedSmartCollectionTests: XCTestCase {
    private func saved(id: UUID = UUID(), name: String = "Nhạc yêu thích", rule: String = "recent7", sort: String = "title", query: String = "") -> SavedSmartCollection {
        SavedSmartCollection(id: id, name: name, rule: rule, favoriteOnly: true, downloadedOnly: false, sort: sort, query: query)
    }
    func testValidationAndUniqueIdentity() {
        let value = saved()
        XCTAssertTrue(SavedSmartCollectionPolicy.valid([value]))
        XCTAssertFalse(SavedSmartCollectionPolicy.valid([value, value]))
        XCTAssertFalse(saved(name: "  ").isValid)
        XCTAssertFalse(saved(name: " name ").isValid)
        XCTAssertFalse(saved(rule: "unknown").isValid)
        XCTAssertFalse(saved(sort: "unknown").isValid)
        XCTAssertFalse(saved(query: String(repeating: "x", count: 2_001)).isValid)
        XCTAssertFalse(SavedSmartCollectionPolicy.valid((0...100).map { _ in saved() }))
    }
    func testBackupRoundTripAndRejectInvalid() throws {
        let value = saved(query: "Đà Nẵng")
        let backup = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:], smartCollections: [value])
        XCTAssertTrue(backup.isValid())
        let restored = try JSONDecoder().decode(LibraryBackup.self, from: JSONEncoder().encode(backup))
        XCTAssertEqual(restored.smartCollections, [value])
        var invalid = backup
        invalid.smartCollections = [value, value]
        XCTAssertFalse(invalid.isValid())
        let old = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:])
        XCTAssertNil(try JSONDecoder().decode(LibraryBackup.self, from: JSONEncoder().encode(old)).smartCollections)
    }
    func testOldRulesDecodeAndNewFiltersRoundTrip() throws {
        let old = #"{"id":"5DFB53E1-AD5B-4DB8-A29E-6AEE8C24DD56","name":"Old","rule":"all","favoriteOnly":false,"downloadedOnly":false,"sort":"title","query":""}"#
        var value = try JSONDecoder().decode(SavedSmartCollection.self, from: Data(old.utf8))
        XCTAssertTrue(value.isValid)
        XCTAssertNil(value.artistFilter)
        XCTAssertNil(value.minimumPlays)
        value.artistFilter = "Đà Nẵng"
        value.albumFilter = "Mùa hè"
        value.genreFilter = "Pop"
        value.minimumPlays = 5
        XCTAssertEqual(try JSONDecoder().decode(SavedSmartCollection.self, from: JSONEncoder().encode(value)), value)
        XCTAssertTrue(value.isValid)
        value.minimumPlays = -1
        XCTAssertFalse(value.isValid)
        value.minimumPlays = 3
        value.genreFilter = String(repeating: "x", count: 2_001)
        XCTAssertFalse(value.isValid)
    }
}
