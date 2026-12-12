import Foundation
import XCTest
@testable import Onye

final class SubsonicSavedQueueTests: XCTestCase {
    func testReadAndFilterWithoutDeduplicating() throws {
        let json = #"{"current":123,"position":"12345","entry":[{"id":"123","title":"Song","isDir":false,"isVideo":false,"type":"music"},{"id":"123","title":"Song duplicate"},{"id":"v","title":"Video","isVideo":true},{"id":"d","title":"Folder","isDir":"true"},{"id":"p","title":"Podcast","type":"podcast"},{"title":"Missing ID"}]}"#
        let saved = try JSONDecoder().decode(SubsonicSavedQueue.self, from: Data(json.utf8))
        let plan = SubsonicSavedQueuePolicy.plan(saved)
        XCTAssertEqual(plan.songs.map(\.id), ["123", "123"])
        XCTAssertEqual(plan.unsupported, 4)
        XCTAssertEqual(plan.currentMatches, 2)
        XCTAssertEqual(plan.positionSeconds, 12)
        XCTAssertEqual(plan.omitted, 0)
    }
    func testDefaultPositionAndInvalidFlagsFailClosed() throws {
        let json = #"{"current":"x","entry":{"id":"x","title":"X","isDir":"unknown"}}"#
        let saved = try JSONDecoder().decode(SubsonicSavedQueue.self, from: Data(json.utf8))
        let plan = SubsonicSavedQueuePolicy.plan(saved)
        XCTAssertEqual(plan.positionSeconds, 0)
        XCTAssertEqual(plan.unsupported, 1)
        XCTAssertNil(plan.currentTitle)
        XCTAssertTrue(plan.songs.isEmpty)
    }
    func testInvalidPositionNotUsed() throws {
        let json = #"{"current":"x","position":-1,"entry":[{"id":"x","title":"X"}]}"#
        let plan = SubsonicSavedQueuePolicy.plan(try JSONDecoder().decode(SubsonicSavedQueue.self, from: Data(json.utf8)))
        XCTAssertNil(plan.positionSeconds)
        XCTAssertEqual(plan.currentTitle, "X")
    }
}

extension SubsonicSavedQueueTests {
    func testResumeCandidateRequiresUnambiguousCurrentAndValidPosition() throws {
        let json = #"{"current":"x","position":1500,"entry":[{"id":"x","title":"X"},{"id":"y","title":"Y"}]}"#
        let plan = SubsonicSavedQueuePolicy.plan(try JSONDecoder().decode(SubsonicSavedQueue.self, from: Data(json.utf8)))
        let candidate = try XCTUnwrap(ServerQueueResumePolicy.candidate(plan))
        XCTAssertEqual(candidate.currentIndex, 0)
        XCTAssertEqual(candidate.position, 1)
        let draft = ServerQueueResumeDraft(candidate: candidate, previousQueue: ["local"], previousCurrent: "local", previousShuffle: false, bitrate: 0)
        func valid(_ queue: [String], _ current: String?, _ shuffle: Bool, _ bitrate: Int, _ ids: [String], _ candidate: ServerQueueResumeCandidate?) -> Bool {
            ServerQueueResumePolicy.valid(draft, candidate: candidate, songIDs: ids, queue: queue, current: current, shuffle: shuffle, bitrate: bitrate)
        }
        XCTAssertTrue(valid(["local"], "local", false, 0, ["x", "y"], candidate))
        XCTAssertFalse(valid(["other"], "local", false, 0, ["x", "y"], candidate))
        XCTAssertFalse(valid(["local"], "other", false, 0, ["x", "y"], candidate))
        XCTAssertFalse(valid(["local"], "local", true, 0, ["x", "y"], candidate))
        XCTAssertFalse(valid(["local"], "local", false, 320, ["x", "y"], candidate))
        XCTAssertFalse(valid(["local"], "local", false, 0, ["y", "x"], candidate))
        XCTAssertFalse(valid(["local"], "local", false, 0, ["x", "y"], nil))
        let duplicate = #"{"current":"x","position":0,"entry":[{"id":"x","title":"One"},{"id":"x","title":"Two"}]}"#
        let duplicatePlan = SubsonicSavedQueuePolicy.plan(try JSONDecoder().decode(SubsonicSavedQueue.self, from: Data(duplicate.utf8)))
        XCTAssertNil(ServerQueueResumePolicy.candidate(duplicatePlan))
    }
}
