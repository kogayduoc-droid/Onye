import Foundation
import XCTest
@testable import Onye

final class ImportScratchFilesTests: XCTestCase {
    func testScanAndRecheckBeforeDeletion() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let old = dir.appendingPathComponent(".import-" + UUID().uuidString)
        let recent = dir.appendingPathComponent(".import-" + UUID().uuidString)
        let other = dir.appendingPathComponent(".import-not-uuid")
        for url in [old, recent, other] { XCTAssertTrue(fm.createFile(atPath: url.path, contents: Data([1]))) }
        let now = Date()
        for url in [old, other] { try fm.setAttributes([.modificationDate: now.addingTimeInterval(-8 * 86400)], ofItemAtPath: url.path) }
        let result = try ImportScratchFiles.scan(directory: dir, now: now)
        XCTAssertEqual(result.files.count, 1)
        XCTAssertFalse(result.truncated)
        let item = try XCTUnwrap(result.files.first)
        try Data([1, 2]).write(to: old)
        XCTAssertThrowsError(try ImportScratchFiles.remove(item, directory: dir, now: now))
        XCTAssertTrue(fm.fileExists(atPath: old.path))
        try fm.setAttributes([.modificationDate: now.addingTimeInterval(-8 * 86400)], ofItemAtPath: old.path)
        let fresh = try XCTUnwrap(ImportScratchFiles.scan(directory: dir, now: now).files.first)
        try ImportScratchFiles.remove(fresh, directory: dir, now: now)
        XCTAssertFalse(fm.fileExists(atPath: old.path))
        XCTAssertTrue(fm.fileExists(atPath: recent.path))
        XCTAssertTrue(fm.fileExists(atPath: other.path))
    }
    func testRejectsForgedPath() {
        let item = ImportScratchFile(name: "../song.mp3", size: 1, modified: .distantPast, device: 0, inode: 0)
        XCTAssertThrowsError(try ImportScratchFiles.remove(item, directory: FileManager.default.temporaryDirectory))
    }
    func testSameSizeAndDateReplacementIsNotDeleted() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let original = dir.appendingPathComponent(".import-" + UUID().uuidString)
        let replacement = dir.appendingPathComponent("replacement")
        let held = dir.appendingPathComponent("held")
        let now = Date()
        let oldDate = now.addingTimeInterval(-8 * 86400)
        try Data([1, 2, 3]).write(to: original)
        try Data([7, 8, 9]).write(to: replacement)
        try fm.setAttributes([.modificationDate: oldDate], ofItemAtPath: original.path)
        try fm.setAttributes([.modificationDate: oldDate], ofItemAtPath: replacement.path)
        let before = try XCTUnwrap(ImportScratchFiles.candidate(original, now: now))
        // Giữ inode cũ tồn tại để không thể được tái sử dụng trong phép thử.
        try fm.moveItem(at: original, to: held)
        try fm.moveItem(at: replacement, to: original)
        let after = try XCTUnwrap(ImportScratchFiles.candidate(original, now: now))
        XCTAssertEqual(before.size, after.size)
        XCTAssertEqual(before.modified, after.modified)
        XCTAssertNotEqual(before, after)
        XCTAssertThrowsError(try ImportScratchFiles.remove(before, directory: dir, now: now))
        XCTAssertEqual(try Data(contentsOf: original), Data([7, 8, 9]))
        XCTAssertEqual(try Data(contentsOf: held), Data([1, 2, 3]))
    }

    func testReplacingCandidateWithSymlinkIsRejected() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }
        let original = dir.appendingPathComponent(".import-" + UUID().uuidString)
        let target = dir.appendingPathComponent("target")
        let now = Date()
        try Data([1]).write(to: original)
        try Data([2]).write(to: target)
        try fm.setAttributes([.modificationDate: now.addingTimeInterval(-8 * 86400)], ofItemAtPath: original.path)
        let before = try XCTUnwrap(ImportScratchFiles.candidate(original, now: now))
        try fm.removeItem(at: original)
        try fm.createSymbolicLink(at: original, withDestinationURL: target)
        XCTAssertNil(ImportScratchFiles.candidate(original, now: now))
        XCTAssertThrowsError(try ImportScratchFiles.remove(before, directory: dir, now: now))
        XCTAssertEqual(try Data(contentsOf: target), Data([2]))
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: original.path), target.path)
    }

}
