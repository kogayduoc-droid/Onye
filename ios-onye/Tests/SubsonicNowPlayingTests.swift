import Foundation
import XCTest
@testable import Onye

final class SubsonicNowPlayingTests: XCTestCase {
    func testDecodeOptionalFieldsAndUnknownStatus() throws {
        let json = #"{"entry":[{"title":"Song","artist":"Artist","username":"User","playerName":"Device","minutesAgo":3,"state":"paused"},{"title":" ","minutesAgo":"9","state":"unexpected"}]}"#
        let collection = try JSONDecoder().decode(SubsonicNowPlayingCollection.self, from: Data(json.utf8))
        let entries = try XCTUnwrap(collection.entry?.items)
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].displayTitle, "Song")
        XCTAssertEqual(entries[0].displayUser, "User")
        XCTAssertEqual(entries[0].displayState, "Tạm dừng")
        XCTAssertEqual(entries[0].displayAge, "Cập nhật khoảng 3 phút trước")
        XCTAssertEqual(entries[1].displayTitle, "Không rõ tên bài")
        XCTAssertEqual(entries[1].displayState, "Không rõ trạng thái")
        XCTAssertEqual(entries[1].displayAge, "Cập nhật khoảng 9 phút trước")
    }
    func testSingletonSanitizationAndLimit() throws {
        let json = #"{"entry":{"title":"abc\nxyz","minutesAgo":-1,"username":null}}"#
        let collection = try JSONDecoder().decode(SubsonicNowPlayingCollection.self, from: Data(json.utf8))
        let entry = try XCTUnwrap(collection.entry?.items.first)
        XCTAssertEqual(entry.displayTitle, "abcxyz")
        XCTAssertEqual(entry.displayUser, "Không rõ tài khoản")
        XCTAssertEqual(entry.displayAge, "Không rõ thời điểm cập nhật")
        let limited = SubsonicNowPlayingPolicy.limit(Array(repeating: entry, count: 2_001))
        XCTAssertEqual(limited.entries.count, 2_000)
        XCTAssertTrue(limited.truncated)
        XCTAssertFalse(SubsonicNowPlayingPolicy.limit([entry]).truncated)
    }
}
