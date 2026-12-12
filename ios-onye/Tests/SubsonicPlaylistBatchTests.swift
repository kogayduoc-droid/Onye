import Foundation
import XCTest
@testable import Onye

final class SubsonicPlaylistBatchTests: XCTestCase {
    func testPreservesOrderAndOccurrences() throws {
        let plan = SubsonicPlaylistBatch.plan(["first", "second", "first", ""])
        XCTAssertEqual(plan.ids, ["first", "second", "first"])
        XCTAssertEqual(plan.invalid, 1)
        let parameters = try XCTUnwrap(SubsonicPlaylistBatch.parameters(playlistID: "playlist", ids: plan.ids))
        XCTAssertEqual(parameters.map(\.name), ["playlistId", "songIdToAdd", "songIdToAdd", "songIdToAdd"])
        XCTAssertEqual(parameters.compactMap(\.value), ["playlist", "first", "second", "first"])
    }
    func testLimitInvalidAndPlaylistValidation() {
        let ids = [""] + (0..<52).map { "song-\($0)" } + [String(repeating: "x", count: 129)]
        let plan = SubsonicPlaylistBatch.plan(ids)
        XCTAssertEqual(plan.ids.count, 50)
        XCTAssertEqual(plan.overLimit, 2)
        XCTAssertEqual(plan.invalid, 2)
        XCTAssertNil(SubsonicPlaylistBatch.parameters(playlistID: "", ids: ["a"]))
        XCTAssertNil(SubsonicPlaylistBatch.parameters(playlistID: "p", ids: []))
        XCTAssertNil(SubsonicPlaylistBatch.parameters(playlistID: "p", ids: Array(repeating: "a", count: 51)))
    }
    func testIDLimitsCountUTF8Bytes() {
        XCTAssertEqual(SubsonicPlaylistBatch.plan([String(repeating: "é", count: 64)]).ids.count, 1)
        XCTAssertEqual(SubsonicPlaylistBatch.plan([String(repeating: "é", count: 65)]).invalid, 1)
    }
}
