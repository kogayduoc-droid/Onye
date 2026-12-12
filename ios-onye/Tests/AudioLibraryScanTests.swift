import Foundation
import XCTest
@testable import Onye

final class AudioLibraryScanTests: XCTestCase {
    func testOnlyVisibleRegularSupportedAudioFilesAppear() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        for name in ["song.MP3", "book.m4b", "notes.txt", ".hidden.mp3", ".import-test.mp3", "cover.jpg"] {
            try Data([1]).write(to: root.appendingPathComponent(name))
        }
        try fm.createDirectory(at: root.appendingPathComponent("folder.mp3"), withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: root.appendingPathComponent("alias.mp3"), withDestinationURL: root.appendingPathComponent("song.MP3"))
        let names = try Set(AudioLibraryScan.entries(in: root).map { $0.url.lastPathComponent })
        XCTAssertEqual(names, ["song.MP3", "book.m4b"])
    }
    func testAvailabilityRechecksCurrentFileAndFolder() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let other = root.appendingPathComponent("other", isDirectory: true)
        try fm.createDirectory(at: other, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let file = root.appendingPathComponent("song.mp3")
        try Data([1]).write(to: file)
        XCTAssertTrue(AudioLibraryScan.isAvailable(file, in: root))
        XCTAssertFalse(AudioLibraryScan.isAvailable(file, in: other))
        try fm.removeItem(at: file)
        XCTAssertFalse(AudioLibraryScan.isAvailable(file, in: root))
        try fm.createSymbolicLink(at: file, withDestinationURL: other)
        XCTAssertFalse(AudioLibraryScan.isAvailable(file, in: root))
    }
    func testConservativePresenceKeepsExistingNamesEvenIfNotAudio() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        try Data([1]).write(to: root.appendingPathComponent("Song.MP3"))
        try fm.createDirectory(at: root.appendingPathComponent("folder.mp3"), withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: root.appendingPathComponent("alias.mp3"), withDestinationURL: root.appendingPathComponent("missing-target"))
        let selected: Set<String> = ["song.mp3", "folder.mp3", "alias.mp3", "missing.mp3"]
        let existing = try AudioLibraryScan.conservativelyPresent(selected, in: root)
        XCTAssertEqual(existing, ["song.mp3", "folder.mp3", "alias.mp3"])
        let plan = try XCTUnwrap(PlaylistMissingRemoval.plan(ids: ["song.mp3", "missing.mp3"], available: existing, selected: selected))
        XCTAssertEqual(plan.result, ["song.mp3"])
        XCTAssertEqual(plan.removed, 1)
    }
    func testConservativePresenceRejectsMissingDirectory() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        XCTAssertThrowsError(try AudioLibraryScan.conservativelyPresent(["song.mp3"], in: missing))
    }
    func testMissingDirectoryThrows() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        XCTAssertThrowsError(try AudioLibraryScan.entries(in: missing))
    }
    func testReadFailureRejectsEntireScanInsteadOfReturningPartialResults() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        for name in ["one.mp3", "two.mp3"] { try Data([1]).write(to: root.appendingPathComponent(name)) }
        struct ProbeFailure: Error { }
        XCTAssertThrowsError(try AudioLibraryScan.entries(in: root) { url in
            if url.lastPathComponent == "two.mp3" { throw ProbeFailure() }
            return AudioLibraryProbe(isRegularFile: true, isSymbolicLink: false, createdAt: nil)
        }) { error in
            guard let failure = error as? AudioLibraryScan.Failure, case .unreadableCandidate = failure else { return XCTFail("Expected incomplete scan error") }
        }
        XCTAssertEqual(try Set(AudioLibraryScan.entries(in: root).map { $0.url.lastPathComponent }), ["one.mp3", "two.mp3"])
    }

    func testUnknownFileTypeFailsButKnownNonFileAndSymlinkAreSkipped() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        try Data([1]).write(to: root.appendingPathComponent("one.mp3"))
        XCTAssertThrowsError(try AudioLibraryScan.entries(in: root) { _ in
            AudioLibraryProbe(isRegularFile: nil, isSymbolicLink: nil, createdAt: nil)
        })
        let directoryResult = try AudioLibraryScan.entries(in: root) { _ in
            AudioLibraryProbe(isRegularFile: false, isSymbolicLink: false, createdAt: nil)
        }
        let symlinkResult = try AudioLibraryScan.entries(in: root) { _ in
            AudioLibraryProbe(isRegularFile: nil, isSymbolicLink: true, createdAt: nil)
        }
        XCTAssertTrue(directoryResult.isEmpty)
        XCTAssertTrue(symlinkResult.isEmpty)
    }

    func testNonAudioAndHiddenEntriesAreNotProbed() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        for name in ["notes.txt", ".hidden.mp3", "visible.mp3"] { try Data([1]).write(to: root.appendingPathComponent(name)) }
        var seen: [String] = []
        let entries = try AudioLibraryScan.entries(in: root) { url in
            seen.append(url.lastPathComponent)
            return AudioLibraryProbe(isRegularFile: true, isSymbolicLink: false, createdAt: nil)
        }
        XCTAssertEqual(seen, ["visible.mp3"])
        XCTAssertEqual(entries.map { $0.url.lastPathComponent }, ["visible.mp3"])
    }

    func testCreationDateCanBeMissingWithoutFailingScan() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        try Data([1]).write(to: root.appendingPathComponent("song.mp3"))
        let entries = try AudioLibraryScan.entries(in: root) { _ in
            AudioLibraryProbe(isRegularFile: true, isSymbolicLink: false, createdAt: nil)
        }
        XCTAssertEqual(entries.count, 1)
        XCTAssertNil(entries[0].createdAt)
    }

}
