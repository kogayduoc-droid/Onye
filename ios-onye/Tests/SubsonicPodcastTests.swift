import Foundation
import XCTest
@testable import Onye

final class SubsonicPodcastTests: XCTestCase {
    private func episode(_ json: String) throws -> SubsonicPodcastEpisode {
        try JSONDecoder().decode(SubsonicPodcastEpisode.self, from: Data(json.utf8))
    }
    func testPlayabilityRequiresCompletedStreamAndCorrectChannel() throws {
        let value = try episode(#"{"id":"e1","streamId":"s1","channelId":"c1","status":"completed","title":"Tập 1"}"#)
        XCTAssertTrue(value.playable(channel: "c1"))
        XCTAssertFalse(value.playable(channel: "other"))
        XCTAssertFalse(try episode(#"{"id":"e1","status":"completed"}"#).playable(channel: "c1"))
        XCTAssertFalse(try episode(#"{"id":"e1","streamId":"s1","status":"downloading"}"#).playable(channel: "c1"))
        XCTAssertFalse(try episode(#"{"id":"e1","streamId":"s1","status":"completed","isVideo":true}"#).playable(channel: "c1"))
        XCTAssertFalse(try episode(#"{"id":"e1","streamId":"s1","status":"completed","isVideo":"true"}"#).playable(channel: "c1"))
    }
    func testChannelAndSingleObjectList() throws {
        let raw = #"{"channel":{"id":"c1","title":"Podcast","episode":{"id":"e1","streamId":"s1","status":"completed"}}}"#
        let decoded = try JSONDecoder().decode(SubsonicPodcastCollection.self, from: Data(raw.utf8))
        let channel = try XCTUnwrap(decoded.channel?.items.first)
        XCTAssertTrue(channel.valid)
        XCTAssertEqual(channel.episode?.items.count, 1)
        let episode = try XCTUnwrap(channel.episode?.items.first)
        XCTAssertEqual(SubsonicPodcastPolicy.playable([episode, episode], channel: "c1").count, 1)
    }
}
