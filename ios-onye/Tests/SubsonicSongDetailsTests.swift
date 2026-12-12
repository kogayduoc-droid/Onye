import Foundation
import XCTest
@testable import Onye

final class SubsonicSongDetailsTests: XCTestCase {
    func testTechnicalFieldsDecodeFromSongAndClamp() throws {
        let json = #"{"id":"s","title":"Song","duration":123,"bitRate":"320","samplingRate":96000,"bitDepth":24,"channelCount":2,"size":1048576,"discNumber":2,"track":4,"year":2020,"contentType":"audio/flac"}"#
        let song = try JSONDecoder().decode(SubsonicSong.self, from: Data(json.utf8))
        let info = song.technical
        XCTAssertEqual(info.duration, 123)
        XCTAssertEqual(info.bitrate, 320)
        XCTAssertEqual(info.sampleRate, 96_000)
        XCTAssertEqual(info.bitDepth, 24)
        XCTAssertEqual(info.channels, 2)
        XCTAssertEqual(info.size, 1_048_576)
        XCTAssertEqual(info.disc, 2)
        XCTAssertEqual(info.track, 4)
        XCTAssertEqual(info.year, 2020)
        XCTAssertEqual(info.contentType, "audio/flac")
        XCTAssertTrue(info.hasAny)
    }
    func testBadOptionalTechnicalFieldsDoNotRejectSong() throws {
        let json = #"{"id":"s","title":"Song","duration":-1,"bitRate":"nan","samplingRate":0,"bitDepth":1000,"channelCount":999,"size":-2,"discNumber":0,"track":10000,"year":-1,"contentType":"bad\nvalue"}"#
        let song = try JSONDecoder().decode(SubsonicSong.self, from: Data(json.utf8))
        XCTAssertFalse(song.technical.hasAny)
        XCTAssertEqual(song.title, "Song")
        XCTAssertEqual(SubsonicSongTechnical.durationLabel(125), "2:05")
        XCTAssertEqual(SubsonicSongTechnical.durationLabel(3_661), "1:01:01")
    }
}
