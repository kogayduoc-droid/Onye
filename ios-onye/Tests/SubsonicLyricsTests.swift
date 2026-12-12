import Foundation
import XCTest
@testable import Onye

final class SubsonicLyricsTests: XCTestCase {
    func testSynchronizedOffsetMeansEarlier() throws {
        let json = #"{"lang":"eng","synced":true,"offset":100,"line":[{"start":2000,"value":"Hello"}]}"#
        let entry = try JSONDecoder().decode(SubsonicLyricsEnvelope.Entry.self, from: Data(json.utf8))
        let result = try XCTUnwrap(entry.prepare())
        XCTAssertTrue(result.isTimed)
        XCTAssertEqual(try XCTUnwrap(result.lines.first).time, 1.9, accuracy: 0.001)
    }
    func testPlainAndUnsafeTiming() throws {
        let plain = #"{"lang":"und","synced":false,"line":[{"value":"First"},{"value":"Second"}]}"#
        let entry = try JSONDecoder().decode(SubsonicLyricsEnvelope.Entry.self, from: Data(plain.utf8))
        let result = try XCTUnwrap(entry.prepare())
        XCTAssertFalse(result.isTimed)
        XCTAssertEqual(result.lines.map(\.text), ["First", "Second"])
        let missing = #"{"lang":"und","synced":true,"line":[{"value":"No time"}]}"#
        let invalid = try JSONDecoder().decode(SubsonicLyricsEnvelope.Entry.self, from: Data(missing.utf8))
        XCTAssertNil(invalid.prepare())
    }
    func testLiteralTimestampDoesNotCreateExtraLrcLine() throws {
        let json = #"{"lang":"xxx","synced":true,"line":[{"start":1000,"value":"[00:10] lyric"}]}"#
        let entry = try JSONDecoder().decode(SubsonicLyricsEnvelope.Entry.self, from: Data(json.utf8))
        XCTAssertEqual(entry.prepare()?.lines.count, 1)
        XCTAssertEqual(entry.prepare()?.lines.first?.time, 1)
    }
}

final class SubsonicEnhancedLyricsTests: XCTestCase {
    private func entry(_ json: String) throws -> SubsonicLyricsEnvelope.Entry {
        try JSONDecoder().decode(SubsonicLyricsEnvelope.Entry.self, from: Data(json.utf8))
    }
    func testRejectsEmbeddedLineBreaks() throws {
        for separator in [#"\n"#, #"\r"#, #"\r\n"#, #"\u2028"#] {
            for synced in [true, false] {
                let json = #"{"lang":"vi","synced":\#(synced),"line":[{"start":1000,"value":"Xin\#(separator)chào"}]}"#
                XCTAssertNil(try entry(json).prepare())
            }
        }
    }
    func testCompleteCueSequenceConvertsToEnhancedLRC() throws {
        let json = #"{"kind":"main","lang":"vi","synced":true,"offset":100,"line":[{"start":1000,"value":"Xin chào"}],"cueLine":[{"index":0,"value":"Xin chào","cue":[{"start":1000,"value":"Xin "},{"start":1500,"value":"chào"}]}]}"#
        let value = try entry(json)
        let result = try XCTUnwrap(value.prepare())
        let line = try XCTUnwrap(result.lines.first)
        XCTAssertEqual(line.text, "Xin chào")
        XCTAssertEqual(line.words.map(\.text), ["Xin ", "chào"])
        XCTAssertEqual(line.words[0].time, 0.9, accuracy: 0.001)
        XCTAssertEqual(line.words[1].time, 1.4, accuracy: 0.001)
        XCTAssertTrue(value.label.contains("main"))
    }
    func testIncompleteOrAmbiguousCuesFallBackToWholeLine() throws {
        let incomplete = #"{"kind":"translation","lang":"en","synced":true,"line":[{"start":1000,"value":"Hello world"}],"cueLine":[{"index":0,"value":"Hello world","cue":[{"start":1000,"value":"Hello"}]}]}"#
        let value = try entry(incomplete)
        let line = try XCTUnwrap(value.prepare()?.lines.first)
        XCTAssertEqual(line.text, "Hello world")
        XCTAssertTrue(line.words.isEmpty)
        XCTAssertTrue(value.label.contains("translation"))
        let duplicate = #"{"lang":"en","synced":true,"line":[{"start":1000,"value":"Hi"}],"cueLine":[{"index":0,"value":"Hi","cue":[{"start":1000,"value":"Hi"}]},{"index":0,"value":"Hi","cue":[{"start":1000,"value":"Hi"}]}]}"#
        XCTAssertTrue(try XCTUnwrap(entry(duplicate).prepare()?.lines.first).words.isEmpty)
    }
}
