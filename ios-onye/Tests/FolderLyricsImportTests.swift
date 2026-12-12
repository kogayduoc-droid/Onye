import Foundation
import XCTest
@testable import Onye

final class FolderLyricsImportTests: XCTestCase {
    func testPairsOnlyUniqueExactNamesInSameDirectory() {
        let root = URL(fileURLWithPath: "/tmp/folder", isDirectory: true)
        let a = root.appendingPathComponent("a.mp3")
        let aOther = root.appendingPathComponent("a.flac")
        let b = root.appendingPathComponent("b.mp3")
        let aLRC = root.appendingPathComponent("a.lrc")
        let bLRC = root.appendingPathComponent("b.lrc")
        let pairs = FolderLyricsImport.pairs(audio: [a, aOther, b], lyrics: [aLRC, bLRC], copied: [(a, "a.mp3"), (b, "b (2).mp3")])
        XCTAssertEqual(pairs.count, 1)
        XCTAssertEqual(FolderLyricsImport.ambiguousCount(audio: [a, aOther, b], lyrics: [aLRC, bLRC], copied: [(a, "a.mp3"), (b, "b (2).mp3")]), 1)
        XCTAssertEqual(pairs.first?.0, bLRC)
        XCTAssertEqual(pairs.first?.1, "b (2).mp3")
    }
    func testFolderImportFindsAndParsesSidecarForRenamedFile() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let source = root.appendingPathComponent("source", isDirectory: true)
        let dest = root.appendingPathComponent("destination", isDirectory: true)
        try manager.createDirectory(at: source, withIntermediateDirectories: true)
        try manager.createDirectory(at: dest, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        try Data([1]).write(to: source.appendingPathComponent("song.mp3"))
        try Data("[00:01]Hello".utf8).write(to: source.appendingPathComponent("song.lrc"))
        try Data([2]).write(to: dest.appendingPathComponent("song.mp3"))
        let scan = AudioImportWorker.scanFolder(source, collectSidecars: true)
        XCTAssertEqual(scan.sidecars.count, 1)
        var report = AudioImportWorker.copyFiles(scan.files, destination: dest, renameDuplicates: true)
        FolderLyricsImport.collect(scan: scan, report: &report, cancellation: nil)
        XCTAssertEqual(report.sidecarLyrics["song (2).mp3"], "[00:01]Hello")
        XCTAssertEqual(report.sidecarFailures, 0)
    }
    func testPlainTextAndAmbiguousSidecars() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let source = root.appendingPathComponent("source", isDirectory: true)
        let dest = root.appendingPathComponent("dest", isDirectory: true)
        try manager.createDirectory(at: source, withIntermediateDirectories: true)
        try manager.createDirectory(at: dest, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        try Data([1]).write(to: source.appendingPathComponent("one.mp3"))
        try Data("Plain words".utf8).write(to: source.appendingPathComponent("one.TXT"))
        try Data([2]).write(to: source.appendingPathComponent("two.mp3"))
        try Data("Words".utf8).write(to: source.appendingPathComponent("two.txt"))
        try Data("[00:01]Words".utf8).write(to: source.appendingPathComponent("two.lrc"))
        let scan = AudioImportWorker.scanFolder(source, collectSidecars: true)
        XCTAssertEqual(scan.sidecars.count, 3)
        var report = AudioImportWorker.copyFiles(scan.files, destination: dest, renameDuplicates: false)
        FolderLyricsImport.collect(scan: scan, report: &report, cancellation: nil)
        XCTAssertEqual(report.sidecarLyrics["one.mp3"], LyricsImport.plainMarker + "Plain words")
        XCTAssertNil(report.sidecarLyrics["two.mp3"])
        XCTAssertEqual(report.sidecarAmbiguous, 1)
    }
    func testCancelledScanDoesNotGuessPairings() {
        let scan = AudioFolderScan(files: [], sidecars: [], sidecarsTruncated: false, truncated: false, inaccessible: 0, cancelled: true)
        var report = AudioImportReport()
        FolderLyricsImport.collect(scan: scan, report: &report, cancellation: nil)
        XCTAssertNotNil(report.sidecarWarning)
        XCTAssertTrue(report.sidecarLyrics.isEmpty)
    }
    func testTruncatedScanDoesNotGuessPairings() {
        let scan = AudioFolderScan(files: [], sidecars: [], sidecarsTruncated: false, truncated: true, inaccessible: 0, cancelled: false)
        var report = AudioImportReport()
        FolderLyricsImport.collect(scan: scan, report: &report, cancellation: nil)
        XCTAssertNotNil(report.sidecarWarning)
        XCTAssertTrue(report.sidecarLyrics.isEmpty)
    }
}
