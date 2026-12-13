import XCTest
@testable import Onye

final class M3UCodecTests: XCTestCase {
    func testRoundTripUnicodeAndSpaces() {
        let filenames = ["Bài hát 1.mp3", "#song.m4a", "50%.flac"]
        XCTAssertEqual(M3UCodec.decode(M3UCodec.encode(filenames)), filenames)
    }
    func testRejectsPathsAndURLs() {
        let text = "#EXTM3U\n../secret.mp3\nhttps://evil.test/a.mp3\n%2Fetc%2Fpasswd\n./ok.mp3\n./ok.mp3\n"
        XCTAssertEqual(M3UCodec.decode(Data(text.utf8)), ["ok.mp3"])
    }
    func testOptionalPathBasenameMatchingRejectsURLsAndAmbiguity() throws {
        let input = """
        #EXTM3U
        music/one.mp3
        music/one.mp3
        C:\\Music\\two.mp3
        /mnt/music/three.flac
        folder A/shared.mp3
        folder B/shared.mp3
        https://example.test/not-local.mp3
        file:///other/not-local.mp3
        ../four.mp3
        """
        let strict = try XCTUnwrap(M3UCodec.parse(Data(input.utf8)))
        XCTAssertTrue(strict.names.isEmpty)
        let parsed = try XCTUnwrap(M3UCodec.parse(Data(input.utf8), pathBasenames: true))
        XCTAssertEqual(parsed.names, ["one.mp3", "two.mp3", "three.flac", "four.mp3"])
        XCTAssertEqual(parsed.mappedPathCount, 4)
        XCTAssertEqual(parsed.ambiguousCount, 2)
        XCTAssertEqual(parsed.duplicateCount, 1)
        XCTAssertEqual(parsed.invalidCount, 2)
    }
    func testPathModeRejectsEscapedURLAndPreservesLiteralFilenames() throws {
        let input = "song.mp3\nfolder/song.mp3\nhttps:%2F%2Fexample.com%2Fsecret.mp3\n\n50%.flac\n"
        let result = try XCTUnwrap(M3UCodec.parse(Data(input.utf8), pathBasenames: true))
        XCTAssertEqual(result.names, ["50%.flac"])
        XCTAssertEqual(result.ambiguousCount, 2)
        XCTAssertEqual(result.invalidCount, 1)
    }
    func testReadVariantsAllowsPathOnlyFile() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("list.m3u")
        try Data("folder/track.mp3\n".utf8).write(to: url)
        let result = try M3UCodec.readVariants(url)
        XCTAssertTrue(result.strict.names.isEmpty)
        XCTAssertEqual(result.basename.names, ["track.mp3"])
    }
    func testRejectsInvalidUTF8AndOversized() {
        XCTAssertNil(M3UCodec.decode(Data([0xff, 0xff])))
        XCTAssertNil(M3UCodec.decode(Data(repeating: 1, count: 2_000_001)))
    }
    func testUTF8BOMAndLiteralPercent() {
        let text = "\u{FEFF}#EXTM3U\n50%.flac\n./B%C3%A0i.mp3\n"
        XCTAssertEqual(M3UCodec.decode(Data(text.utf8)), ["50%.flac", "Bài.mp3"])
    }
    func testValidatedExportRoundTripAndRejectsUnsupportedData() throws {
        let names = ["Bài hát.mp3", "50%.flac"]
        let data = try XCTUnwrap(M3UCodec.encodeValidated(names))
        XCTAssertEqual(M3UCodec.decode(data), names)
        XCTAssertNil(M3UCodec.encodeValidated(["a.mp3", "a.mp3"]))
        XCTAssertNil(M3UCodec.encodeValidated(["../outside.mp3"]))
        XCTAssertNil(M3UCodec.encodeValidated((0...10_000).map { "\($0).mp3" }))
        let longNames = (0..<1_100).map { String(repeating: "a", count: 1_900) + String($0) + ".mp3" }
        XCTAssertNil(M3UCodec.encodeValidated(longNames))
    }
    func testPreviewCountsInvalidAndDuplicateEntries() throws {
        let input = "#EXTM3U\n./song.mp3\n./song.mp3\n../outside.mp3\nhttps://example.com/remote.mp3\nmissing.flac\n"
        let result = try XCTUnwrap(M3UCodec.parse(Data(input.utf8)))
        XCTAssertEqual(result.names, ["song.mp3", "missing.flac"])
        XCTAssertEqual(result.invalidCount, 2)
        XCTAssertEqual(result.duplicateCount, 1)
    }
    func testLimitCountsInvalidAndDuplicateLinesToo() {
        let text = Array(repeating: "../bad.mp3", count: 10_001).joined(separator: "\n")
        XCTAssertNil(M3UCodec.parse(Data(text.utf8)))
    }
    func testCoordinatedReaderLoadsM3UAndRejectsWrongExtension() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("list.m3u")
        try Data("song.mp3\n".utf8).write(to: url)
        XCTAssertEqual(try M3UCodec.readImport(url).names, ["song.mp3"])
        XCTAssertThrowsError(try M3UCodec.readImport(folder.appendingPathComponent("list.jpg")))
    }
    func testImportPlanPreservesOrderAndOptionallyMissingNames() throws {
        let parsed = try XCTUnwrap(M3UCodec.parse(Data("a.mp3\nmissing.mp3\nb.mp3\n".utf8)))
        let available: Set<String> = ["a.mp3", "b.mp3"]
        let keep = M3UCodec.plan(parsed, available: available, keepMissing: true)
        XCTAssertEqual(keep.included, ["a.mp3", "missing.mp3", "b.mp3"])
        XCTAssertEqual(keep.availableCount, 2)
        XCTAssertEqual(keep.missingCount, 1)
        XCTAssertEqual(M3UCodec.plan(parsed, available: available, keepMissing: false).included, ["a.mp3", "b.mp3"])
    }
    func testExportScopeIncludesOrExplicitlyOmitsMissing() throws {
        let names = ["a.mp3", "missing.mp3", "b.mp3"]
        let present: Set<String> = ["a.mp3", "b.mp3"]
        let all = try XCTUnwrap(M3UCodec.planExport(names: names, available: present, scope: .all))
        XCTAssertEqual(M3UCodec.decode(all.data), names)
        XCTAssertEqual(all.missing, 1)
        XCTAssertEqual(all.omitted, 0)
        let only = try XCTUnwrap(M3UCodec.planExport(names: names, available: present, scope: .available))
        XCTAssertEqual(M3UCodec.decode(only.data), ["a.mp3", "b.mp3"])
        XCTAssertEqual(only.missing, 1)
        XCTAssertEqual(only.omitted, 1)
    }
    func testExtendedExportRoundTripsNamesAndSafeMetadata() throws {
        let names = ["first.mp3", "second.mp3", "missing.mp3"]
        let metadata = ["first.mp3": M3UExtendedEntry(artist: "Nghệ sĩ", title: "Bài hát - bản live"),
                        "second.mp3": M3UExtendedEntry(artist: "Name - Ambiguous", title: "Title")]
        let plan = try XCTUnwrap(M3UCodec.planExport(names: names, available: ["first.mp3", "second.mp3"], scope: .all, metadata: metadata))
        XCTAssertEqual(plan.extendedEntries, 1)
        XCTAssertEqual(plan.withoutExtendedMetadata, 2)
        XCTAssertEqual(M3UCodec.decode(plan.data), names)
        let extended = try XCTUnwrap(M3UMetadataImport.parse(plan.data))
        XCTAssertEqual(extended.entries, [M3UExtendedEntry(artist: "Nghệ sĩ", title: "Bài hát - bản live")])
    }
    func testExtendedExportSkipsUnsafeMetadataButKeepsFilename() throws {
        let metadata = ["a.mp3": M3UExtendedEntry(artist: "Artist\n#EXTINF:3,Injected", title: "Title")]
        let result = try XCTUnwrap(M3UCodec.encodeExtended(["a.mp3"], metadata: metadata))
        XCTAssertEqual(result.withMetadata, 0)
        XCTAssertEqual(M3UCodec.decode(result.data), ["a.mp3"])
        XCTAssertFalse(try XCTUnwrap(String(data: result.data, encoding: .utf8)).contains("Injected"))
        XCTAssertNil(M3UCodec.encodeExtended(["a.mp3", "a.mp3"], metadata: [:]))
    }
    func testExportScopeRejectsInvalidIncludedIDs() {
        XCTAssertNil(M3UCodec.planExport(names: ["../bad", "a.mp3"], available: ["a.mp3"], scope: .all))
        XCTAssertNotNil(M3UCodec.planExport(names: ["../bad", "a.mp3"], available: ["a.mp3"], scope: .available))
        XCTAssertNil(M3UCodec.planExport(names: ["a.mp3", "a.mp3"], available: ["a.mp3"], scope: .all))
    }
    func testImportPlanSeparatesAmbiguousFromMissingWithBothOptions() throws {
        let parsed = try XCTUnwrap(M3UCodec.parse(Data("a.mp3\nambiguous.mp3\nmissing.mp3\nb.mp3\n".utf8)))
        for keep in [false, true] {
            let plan = M3UCodec.plan(parsed, available: ["a.mp3", "b.mp3", "ambiguous.mp3"],
                                     keepMissing: keep, ambiguous: ["ambiguous.mp3"])
            XCTAssertEqual(plan.availableCount, 2)
            XCTAssertEqual(plan.missingCount, 1)
            XCTAssertEqual(plan.ambiguousCount, 1)
            XCTAssertEqual(plan.included, keep ? ["a.mp3", "missing.mp3", "b.mp3"] : ["a.mp3", "b.mp3"])
        }
    }

    func testImportPlanDetectsChangedAvailableMembersEvenWhenCountsMatch() throws {
        let parsed = try XCTUnwrap(M3UCodec.parse(Data("a.mp3\nb.mp3\n".utf8)))
        let first = M3UCodec.plan(parsed, available: ["a.mp3"], keepMissing: true)
        let second = M3UCodec.plan(parsed, available: ["b.mp3"], keepMissing: true)
        XCTAssertEqual(first.included, second.included)
        XCTAssertEqual(first.availableCount, second.availableCount)
        XCTAssertNotEqual(first, second)
    }

}
