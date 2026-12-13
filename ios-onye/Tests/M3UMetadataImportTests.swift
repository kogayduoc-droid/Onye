import Foundation
import XCTest
@testable import Onye

final class M3UMetadataImportTests: XCTestCase {
    func testReadsExtendedLabelsWithoutUsingURLs() throws {
        let text = """
        #EXTM3U
        #EXTINF:180,Artist - Song
        https://example.org/secret.mp3
        #EXTINF:-1,Other - Another - Part 2
        /storage/never-open.mp3
        #EXTINF:-1,Missing separator
        #EXTINF:-1, - No Artist
        """
        let result = try XCTUnwrap(M3UMetadataImport.parse(Data(text.utf8)))
        XCTAssertEqual(result.entries, [M3UExtendedEntry(artist: "Artist", title: "Song"), M3UExtendedEntry(artist: "Other", title: "Another - Part 2")])
        XCTAssertEqual(result.invalidCount, 2)
    }
    func testResolvesOnlyUniqueExactMetadataAndKeepsOrder() throws {
        let input = M3UExtendedInput(entries: [
            M3UExtendedEntry(artist: "ARTIST", title: "song"),
            M3UExtendedEntry(artist: "ARTIST", title: "song"),
            M3UExtendedEntry(artist: "Artist", title: "Shared"),
            M3UExtendedEntry(artist: "Artist", title: "Missing"),
            M3UExtendedEntry(artist: "Việt", title: "Đường")
        ], invalidCount: 1)
        let tracks = [M3UMetadataTrack(id: "song.mp3", title: "Song", artist: "Artist"),
                      M3UMetadataTrack(id: "a.mp3", title: "Shared", artist: "Artist"),
                      M3UMetadataTrack(id: "b.mp3", title: "Shared", artist: "Artist"),
                      M3UMetadataTrack(id: "accent.mp3", title: "Duong", artist: "Viet")]
        let plan = try XCTUnwrap(M3UMetadataImport.resolve(input, tracks: tracks))
        XCTAssertEqual(plan.ids, ["song.mp3"])
        XCTAssertEqual(plan.duplicates, 1)
        XCTAssertEqual(plan.ambiguous, 1)
        XCTAssertEqual(plan.missing, 2)
        XCTAssertEqual(plan.invalid, 1)
    }
    func testRejectsTooManyEntries() {
        let lines = Array(repeating: "#EXTINF:-1,Artist - Song", count: 10_001).joined(separator: "\n")
        XCTAssertNil(M3UMetadataImport.parse(Data(lines.utf8)))
    }
    func testExactMetadataDoesNotResolveAmbiguousLibraryID() throws {
        let input = M3UExtendedInput(entries: [M3UExtendedEntry(artist: "Artist", title: "Song")], invalidCount: 0)
        let tracks = [M3UMetadataTrack(id: "shared.mp3", title: "Song", artist: "Artist")]
        let result = try XCTUnwrap(M3UMetadataImport.resolve(input, tracks: tracks, ambiguousIDs: ["shared.mp3"]))
        XCTAssertEqual(result.ids, [])
        XCTAssertEqual(result.ambiguous, 1)
        XCTAssertEqual(result.missing, 0)
    }

}
