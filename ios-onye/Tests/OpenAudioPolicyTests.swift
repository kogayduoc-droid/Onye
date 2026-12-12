import Foundation
import XCTest
@testable import Onye

final class OpenAudioPolicyTests: XCTestCase {
    func testOnlyLocalSupportedAudioFiles() throws {
        XCTAssertTrue(OpenAudioPolicy.accepts(URL(fileURLWithPath: "/tmp/Song.MP3")))
        XCTAssertTrue(OpenAudioPolicy.accepts(URL(fileURLWithPath: "/tmp/Song.flac")))
        XCTAssertTrue(OpenAudioPolicy.accepts(URL(fileURLWithPath: "/tmp/Book.M4B")))
        XCTAssertFalse(OpenAudioPolicy.accepts(URL(fileURLWithPath: "/tmp/file.txt")))
        XCTAssertFalse(OpenAudioPolicy.accepts(URL(fileURLWithPath: "/tmp/file")))
        XCTAssertFalse(OpenAudioPolicy.accepts(try XCTUnwrap(URL(string: "https://example.com/song.mp3"))))
        XCTAssertFalse(OpenAudioPolicy.accepts(try XCTUnwrap(URL(string: "file:///tmp/song.mp3?x=1"))))
    }
}
