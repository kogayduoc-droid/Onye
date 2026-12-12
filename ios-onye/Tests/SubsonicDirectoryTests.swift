import Foundation
import XCTest
@testable import Onye

final class SubsonicDirectoryTests: XCTestCase {
    func testIndexSingleAndArrayForms() throws {
        let json = #"{"shortcut":{"id":"s","name":"Shortcut"},"index":[{"artist":{"id":"a","name":"Artist"}}],"child":{"id":"x","title":"Song","isDir":"false"}}"#
        let index = try JSONDecoder().decode(SubsonicIndexes.self, from: Data(json.utf8))
        XCTAssertEqual(index.shortcut?.items.first?.id, "s")
        XCTAssertEqual(index.index?.items.first?.artist?.items.first?.id, "a")
        XCTAssertEqual(index.child?.items.first?.song?.title, "Song")
    }
    func testChildrenSeparateFoldersSongsAndVideos() throws {
        let json = #"{"id":"root","child":[{"id":"dir","title":"Folder","isDir":true},{"id":"song","title":"Track","isDir":false},{"id":"vid","title":"Video","isDir":false,"isVideo":true}]}"#
        let directory = try JSONDecoder().decode(SubsonicDirectory.self, from: Data(json.utf8))
        let children = try XCTUnwrap(directory.child?.items)
        XCTAssertEqual(children.compactMap(\.directoryLink).map(\.id), ["dir"])
        XCTAssertEqual(children.compactMap(\.song).map(\.id), ["song"])
    }
    func testMissingDirectoryFlagRejected() {
        let json = #"{"id":"x","title":"Unknown"}"#
        XCTAssertThrowsError(try JSONDecoder().decode(SubsonicDirectoryChild.self, from: Data(json.utf8)))
    }
    func testIndexesUseFolderScope() {
        XCTAssertEqual(SubsonicFolderPolicy.parameters([], endpoint: "getIndexes", folder: "4").first?.value, "4")
        XCTAssertTrue(SubsonicFolderPolicy.parameters([], endpoint: "getMusicDirectory", folder: "4").isEmpty)
    }
}
