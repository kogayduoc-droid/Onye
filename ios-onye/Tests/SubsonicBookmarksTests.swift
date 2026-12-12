import Foundation
import XCTest
@testable import Onye

final class SubsonicBookmarksTests: XCTestCase {
    func testDecodeAndFilterUnsupported() throws {
        let json = #"{"bookmark":[{"entry":{"id":"1","title":"Song","type":"music","isVideo":false},"position":1234,"changed":"2025-01-01T00:00:00Z"},{"entry":{"id":"2","title":"Video","isVideo":true},"position":12},{"entry":{"id":"3","title":"Invalid"},"position":-1},{"entry":{"id":"4","title":"Missing"}}]}"#
        let response = try JSONDecoder().decode(SubsonicBookmarks.self, from: Data(json.utf8))
        let plan = SubsonicBookmarkPolicy.supported(response.bookmark?.items ?? [])
        XCTAssertEqual(plan.entries.count, 1)
        XCTAssertEqual(plan.skipped, 3)
        XCTAssertEqual(plan.omitted, 0)
        XCTAssertEqual(plan.entries[0].entry?.song?.id, "1")
        XCTAssertEqual(plan.entries[0].seconds, 1.234, accuracy: 0.0001)
    }
    func testSingletonAndTruncation() throws {
        let json = #"{"bookmark":{"entry":{"id":"1","title":"Song"},"position":"0"}}"#
        let response = try JSONDecoder().decode(SubsonicBookmarks.self, from: Data(json.utf8))
        let entry = try XCTUnwrap(response.bookmark?.items.first)
        XCTAssertTrue(entry.playable)
        let plan = SubsonicBookmarkPolicy.supported(Array(repeating: entry, count: 2_001))
        XCTAssertEqual(plan.entries.count, 2_000)
        XCTAssertEqual(plan.omitted, 1)
    }
}

extension SubsonicBookmarksTests {
    func testDeleteRechecksUniquePositionChangeAndComment() throws {
        func read(_ value: String) throws -> [SubsonicBookmark] {
            let collection = try JSONDecoder().decode(SubsonicBookmarks.self, from: Data(value.utf8))
            return collection.bookmark?.items ?? []
        }
        let original = #"{"bookmark":[{"entry":{"id":"s","title":"Song"},"position":1200,"changed":"2025-01-01T00:00:00Z","comment":"old"}]}"#
        let initial = try read(original)
        let draft = try XCTUnwrap(SubsonicBookmarkPolicy.deleteDraft(try XCTUnwrap(initial.first)))
        XCTAssertTrue(SubsonicBookmarkPolicy.matchesFresh(draft, fresh: try read(original)))
        let changedPosition = #"{"bookmark":[{"entry":{"id":"s","title":"Song"},"position":1300,"changed":"2025-01-01T00:00:00Z","comment":"old"}]}"#
        XCTAssertFalse(SubsonicBookmarkPolicy.matchesFresh(draft, fresh: try read(changedPosition)))
        let changedComment = #"{"bookmark":[{"entry":{"id":"s","title":"Song"},"position":1200,"changed":"2025-01-01T00:00:00Z","comment":"new"}]}"#
        XCTAssertFalse(SubsonicBookmarkPolicy.matchesFresh(draft, fresh: try read(changedComment)))
        let duplicates = #"{"bookmark":[{"entry":{"id":"s","title":"Song"},"position":1200,"changed":"2025-01-01T00:00:00Z","comment":"old"},{"entry":{"id":"s","title":"Song"},"position":1200,"changed":"2025-01-01T00:00:00Z","comment":"old"}]}"#
        XCTAssertFalse(SubsonicBookmarkPolicy.matchesFresh(draft, fresh: try read(duplicates)))
        XCTAssertFalse(SubsonicBookmarkPolicy.matchesFresh(draft, fresh: []))
        let missingChanged = #"{"bookmark":[{"entry":{"id":"s","title":"Song"},"position":1200}]}"#
        XCTAssertNil(SubsonicBookmarkPolicy.deleteDraft(try XCTUnwrap(read(missingChanged).first)))
    }
}
