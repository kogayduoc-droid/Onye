import XCTest
@testable import Onye

final class LastResultCacheTests: XCTestCase {
    func testMatchingKeysAndInvalidation() {
        let cache = LastResultCache<String, [Int]>()
        XCTAssertNil(cache.get("a"))
        cache.store([1, 2], for: "a")
        XCTAssertEqual(cache.get("a"), [1, 2])
        XCTAssertNil(cache.get("b"))
        cache.store([], for: "b")
        XCTAssertEqual(cache.get("b"), [])
        XCTAssertNil(cache.get("a"))
        cache.clear()
        XCTAssertNil(cache.get("b"))
    }
    func testFilterKeyIncludesAllOptions() {
        let key = LibraryFilterKey(query: "x", favoritesOnly: false, downloadedOnly: false, sort: .title, localeIdentifier: "vi_VN")
        XCTAssertNotEqual(key, LibraryFilterKey(query: "x", favoritesOnly: true, downloadedOnly: false, sort: .title, localeIdentifier: "vi_VN"))
        XCTAssertNotEqual(key, LibraryFilterKey(query: "y", favoritesOnly: false, downloadedOnly: false, sort: .title, localeIdentifier: "vi_VN"))
        XCTAssertNotEqual(key, LibraryFilterKey(query: "x", favoritesOnly: false, downloadedOnly: true, sort: .title, localeIdentifier: "vi_VN"))
        XCTAssertNotEqual(key, LibraryFilterKey(query: "x", favoritesOnly: false, downloadedOnly: false, sort: .album, localeIdentifier: "vi_VN"))
        XCTAssertNotEqual(key, LibraryFilterKey(query: "x", favoritesOnly: false, downloadedOnly: false, sort: .title, localeIdentifier: "en_US"))
        XCTAssertNotEqual(key, LibraryFilterKey(query: "x", favoritesOnly: false, downloadedOnly: false, sort: .title, localeIdentifier: "vi_VN", listenFilter: .unrecorded))
    }
}
