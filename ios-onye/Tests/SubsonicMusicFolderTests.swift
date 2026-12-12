import Foundation
import XCTest
@testable import Onye

final class SubsonicMusicFolderTests: XCTestCase {
    func testDecodeNumericAndStringFolderIDs() throws {
        let text = #"{"musicFolder":[{"id":1,"name":"Music"},{"id":"folder&2","name":"Khác"}]}"#
        let result = try JSONDecoder().decode(SubsonicMusicFolders.self, from: Data(text.utf8))
        XCTAssertEqual(result.musicFolder?.map(\.id), ["1", "folder&2"])
        XCTAssertTrue(result.musicFolder?.allSatisfy(\.isValid) ?? false)
    }
    func testOnlySupportedEndpointsReceiveScope() {
        let supported = SubsonicFolderPolicy.parameters([], endpoint: "getAlbumList2", folder: "1&2")
        XCTAssertEqual(supported.first?.name, "musicFolderId")
        XCTAssertEqual(supported.first?.value, "1&2")
        XCTAssertTrue(SubsonicFolderPolicy.parameters([], endpoint: "getGenres", folder: "1").isEmpty)
        XCTAssertTrue(SubsonicFolderPolicy.parameters([], endpoint: "star", folder: "1").isEmpty)
        XCTAssertTrue(SubsonicFolderPolicy.parameters([], endpoint: "search3", folder: nil).isEmpty)
        let existing = [URLQueryItem(name: "musicFolderId", value: "old")]
        XCTAssertEqual(SubsonicFolderPolicy.parameters(existing, endpoint: "search3", folder: "new").count, 1)
    }
    func testFolderValidation() throws {
        let invalid = try JSONDecoder().decode(SubsonicMusicFolder.self, from: Data(#"{"id":"","name":"Music"}"#.utf8))
        XCTAssertFalse(invalid.isValid)
    }
}
