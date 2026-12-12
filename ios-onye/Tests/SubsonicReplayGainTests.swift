import Foundation
import XCTest
@testable import Onye

final class SubsonicReplayGainTests: XCTestCase {
    func testOptionalGainAndPeakAreValidated() throws {
        let json = #"{"id":"a","title":"Song","replayGain":{"trackGain":-6,"albumGain":"3.0","trackPeak":1.25,"albumPeak":"2","baseGain":-4,"fallbackGain":-8}}"#
        let song = try JSONDecoder().decode(SubsonicSong.self, from: Data(json.utf8))
        let info = try XCTUnwrap(song.serverReplayGain)
        XCTAssertEqual(info.trackGain, -6)
        XCTAssertEqual(info.albumGain, 3)
        XCTAssertEqual(info.trackPeak, 1.25)
        XCTAssertEqual(info.baseGain, -4)
        XCTAssertEqual(info.fallbackGain, -8)
        XCTAssertEqual(info.tags.multiplier(mode: .off), 1)
        XCTAssertEqual(info.tags.multiplier(mode: .track), Float(pow(10.0, -6.0 / 20)), accuracy: 0.0001)
        XCTAssertEqual(info.tags.multiplier(mode: .album), 0.5, accuracy: 0.0001)
    }
    func testMalformedAndMissingDataAreIgnored() throws {
        let json = #"{"id":"a","title":"Song","replayGain":{"trackGain":"nan","albumGain":100,"trackPeak":0,"albumPeak":101,"baseGain":"infinity"}}"#
        let song = try JSONDecoder().decode(SubsonicSong.self, from: Data(json.utf8))
        let info = try XCTUnwrap(song.serverReplayGain)
        XCTAssertFalse(info.hasAny)
        XCTAssertEqual(info.tags.multiplier(mode: .track), 1)
        let noGain = try JSONDecoder().decode(SubsonicSong.self, from: Data(#"{"id":"b","title":"Other"}"#.utf8))
        XCTAssertNil(noGain.serverReplayGain)
    }
    func testBaseAndFallbackAreNotUsed() throws {
        let json = #"{"baseGain":-8,"fallbackGain":-10}"#
        let info = try JSONDecoder().decode(SubsonicReplayGain.self, from: Data(json.utf8))
        XCTAssertEqual(info.tags.multiplier(mode: .track), 1)
        XCTAssertEqual(info.tags.multiplier(mode: .album), 1)
    }
}
