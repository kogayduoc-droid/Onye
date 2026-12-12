import Foundation
import XCTest
@testable import Onye

final class SubsonicQueueSaveTests: XCTestCase {
    private let server = URL(string: "https://music.example")!
    private func item(_ track: String, _ song: String, server: URL? = nil, user: String = "alice") -> ServerQueueSaveItem {
        ServerQueueSaveItem(trackID: "subsonic:" + track, songID: song,
                            sourceKey: SubsonicQueueSavePolicy.sourceKey(server: server ?? self.server, user: user, songID: song))
    }
    func testSameAccountAndUniqueCurrent() {
        let items = [item("1", "song1"), item("2", "song2"), item("3", "song2")]
        XCTAssertTrue(SubsonicQueueSavePolicy.eligible(items: items, current: "subsonic:1", server: server, user: "alice"))
        XCTAssertFalse(SubsonicQueueSavePolicy.eligible(items: items, current: "subsonic:2", server: server, user: "alice"))
        XCTAssertFalse(SubsonicQueueSavePolicy.eligible(items: items, current: "subsonic:1", server: server, user: "bob"))
        XCTAssertFalse(SubsonicQueueSavePolicy.eligible(items: items, current: "subsonic:1", server: URL(string: "https://other.example")!, user: "alice"))
        XCTAssertFalse(SubsonicQueueSavePolicy.eligible(items: [], current: nil, server: server, user: "alice"))
        XCTAssertFalse(SubsonicQueueSavePolicy.eligible(items: [item("1", "song"), item("1", "song")], current: "subsonic:1", server: server, user: "alice"))
        let local = ServerQueueSaveItem(trackID: "local.mp3", songID: nil, sourceKey: nil)
        XCTAssertFalse(SubsonicQueueSavePolicy.eligible(items: [item("1", "song"), local], current: "subsonic:1", server: server, user: "alice"))
    }
    func testParametersPreserveDuplicatesAndMilliseconds() throws {
        let items = [item("1", "a"), item("2", "b"), item("3", "b")]
        let params = try XCTUnwrap(SubsonicQueueSavePolicy.parameters(items: items, current: "subsonic:1", position: 1.2349))
        XCTAssertEqual(params.filter { $0.name == "id" }.compactMap(\.value), ["a", "b", "b"])
        XCTAssertEqual(params.first { $0.name == "current" }?.value, "a")
        XCTAssertEqual(params.first { $0.name == "position" }?.value, "1234")
        XCTAssertNil(SubsonicQueueSavePolicy.milliseconds(.nan))
        XCTAssertNil(SubsonicQueueSavePolicy.milliseconds(-1))
        XCTAssertNil(SubsonicQueueSavePolicy.milliseconds(604_801))
        XCTAssertNotNil(SubsonicQueueSavePolicy.milliseconds(604_800))
        XCTAssertFalse(SubsonicQueueSavePolicy.eligible(items: (0...100).map { item(String($0), String($0)) }, current: "subsonic:0", server: server, user: "alice"))
    }
}
