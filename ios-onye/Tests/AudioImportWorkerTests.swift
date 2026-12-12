import Foundation
import XCTest
@testable import Onye

final class AudioImportWorkerTests: XCTestCase {
    func testScanFindsAudioRecursivelyAndSkipsLinksAndOtherFiles() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let nested = root.appendingPathComponent("nested", isDirectory: true)
        try manager.createDirectory(at: nested, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        try Data([1]).write(to: root.appendingPathComponent("one.mp3"))
        try Data([1]).write(to: nested.appendingPathComponent("two.FLAC"))
        try Data([1]).write(to: root.appendingPathComponent("notes.txt"))
        try manager.createSymbolicLink(at: root.appendingPathComponent("link.mp3"), withDestinationURL: root.appendingPathComponent("one.mp3"))
        let scan = AudioImportWorker.scanFolder(root)
        XCTAssertEqual(Set(scan.files.map(\.lastPathComponent)), Set(["one.mp3", "two.FLAC"]))
        XCTAssertFalse(scan.truncated)
    }
    func testFileLimitReportsTruncation() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        try Data([1]).write(to: root.appendingPathComponent("one.mp3"))
        try Data([1]).write(to: root.appendingPathComponent("two.mp3"))
        let scan = AudioImportWorker.scanFolder(root, maximumFiles: 1)
        XCTAssertEqual(scan.files.count, 1)
        XCTAssertTrue(scan.truncated)
    }
    func testCopyRenamesDuplicatesWithoutOverwriting() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let sourceFolder = root.appendingPathComponent("source", isDirectory: true)
        let destination = root.appendingPathComponent("destination", isDirectory: true)
        try manager.createDirectory(at: sourceFolder, withIntermediateDirectories: true)
        try manager.createDirectory(at: destination, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let source = sourceFolder.appendingPathComponent("song.mp3")
        let existing = destination.appendingPathComponent("song.mp3")
        try Data([1]).write(to: source)
        try Data([2]).write(to: existing)
        let skipped = AudioImportWorker.copyFiles([source], destination: destination, renameDuplicates: false)
        XCTAssertEqual(skipped.skipped, 1)
        let copied = AudioImportWorker.copyFiles([source], destination: destination, renameDuplicates: true)
        XCTAssertEqual(copied.imported, 1)
        XCTAssertEqual(copied.renamed, 1)
        XCTAssertEqual(try Data(contentsOf: existing), Data([2]))
        XCTAssertEqual(try Data(contentsOf: destination.appendingPathComponent("song (2).mp3")), Data([1]))
    }
    func testCancellationBeforeCopyDoesNotChangeFiles() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let source = root.appendingPathComponent("song.mp3")
        try Data([1]).write(to: source)
        let destination = root.appendingPathComponent("destination", isDirectory: true)
        try manager.createDirectory(at: destination, withIntermediateDirectories: true)
        let cancellation = ImportCancellation()
        cancellation.cancel()
        let report = AudioImportWorker.copyFiles([source], destination: destination, renameDuplicates: true, cancellation: cancellation)
        XCTAssertTrue(report.cancelled)
        XCTAssertEqual(report.imported, 0)
        XCTAssertFalse(manager.fileExists(atPath: destination.appendingPathComponent("song.mp3").path))
        XCTAssertTrue(AudioImportWorker.scanFolder(root, cancellation: cancellation).cancelled)
    }
    func testSelectedLimitReportsUnprocessedFilesAndCapsProgress() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let destination = root.appendingPathComponent("destination", isDirectory: true)
        try manager.createDirectory(at: destination, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        // Repeated nonexistent URLs avoid creating a thousand files; each failed read is counted.
        let source = root.appendingPathComponent("missing.mp3")
        let sources = Array(repeating: source, count: AudioImportWorker.maximumSelectedFiles + 1)
        var progressEvents = 0
        let report = AudioImportWorker.copyFiles(sources, destination: destination, renameDuplicates: false) { _, total in
            progressEvents += 1
            XCTAssertEqual(total, AudioImportWorker.maximumSelectedFiles)
        }
        XCTAssertEqual(report.failureCount, AudioImportWorker.maximumSelectedFiles)
        XCTAssertEqual(report.failures.count, AudioImportWorker.maximumDisplayedFailures)
        XCTAssertNotNil(report.scanWarning)
        XCTAssertLessThan(progressEvents, 50)
    }

    func testCancelAfterFirstProgressKeepsImportedFile() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let destination = root.appendingPathComponent("destination", isDirectory: true)
        try manager.createDirectory(at: destination, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let first = root.appendingPathComponent("first.mp3")
        let second = root.appendingPathComponent("second.mp3")
        try Data([1]).write(to: first)
        try Data([2]).write(to: second)
        let cancel = ImportCancellation()
        let report = AudioImportWorker.copyFiles([first, second], destination: destination, renameDuplicates: false, cancellation: cancel) { completed, _ in
            if completed == 1 { cancel.cancel() }
        }
        XCTAssertTrue(report.cancelled)
        XCTAssertEqual(report.imported, 1)
        XCTAssertTrue(manager.fileExists(atPath: destination.appendingPathComponent("first.mp3").path))
        XCTAssertFalse(manager.fileExists(atPath: destination.appendingPathComponent("second.mp3").path))
    }
    func testBoundedCopyLimitAndCancellationDuringFile() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let source = root.appendingPathComponent("source.mp3")
        let partial = root.appendingPathComponent("partial")
        try Data(repeating: 42, count: 1_048_580).write(to: source)
        XCTAssertThrowsError(try AudioImportWorker.copyBounded(from: source, to: partial, maximumBytes: 100))
        XCTAssertFalse(manager.fileExists(atPath: partial.path))
        let cancellation = ImportCancellation()
        XCTAssertThrowsError(try AudioImportWorker.copyBounded(from: source, to: partial, cancellation: cancellation) {
            cancellation.cancel()
        }) { error in
            guard let failure = error as? AudioImportWorker.CopyFailure, case .cancelled = failure else { return XCTFail("Expected cancellation") }
        }
        // copyFiles is responsible for removing the partial file when the helper fails.
        try manager.removeItem(at: partial)
        try AudioImportWorker.copyBounded(from: source, to: partial)
        XCTAssertEqual(try Data(contentsOf: partial), try Data(contentsOf: source))
    }
    func testBoundedCopyDetectsSourceChangedDuringRead() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let source = root.appendingPathComponent("source.mp3")
        let partial = root.appendingPathComponent("partial")
        try Data(repeating: 42, count: 1_048_580).write(to: source)
        var changed = false
        XCTAssertThrowsError(try AudioImportWorker.copyBounded(from: source, to: partial) {
            guard !changed else { return }
            changed = true
            if let handle = try? FileHandle(forWritingTo: source) {
                try? handle.seekToEnd()
                try? handle.write(contentsOf: Data([1, 2, 3]))
                try? handle.close()
            }
        }) { error in
            guard let failure = error as? AudioImportWorker.CopyFailure, case .changed = failure else { return XCTFail("Expected changed source") }
        }
    }
    func testEmptyFileIsNotImported() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let destination = root.appendingPathComponent("destination", isDirectory: true)
        try manager.createDirectory(at: destination, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let source = root.appendingPathComponent("empty.mp3")
        try Data().write(to: source)
        let report = AudioImportWorker.copyFiles([source], destination: destination, renameDuplicates: false)
        XCTAssertEqual(report.imported, 0)
        XCTAssertEqual(report.failureCount, 1)
        XCTAssertTrue(try manager.contentsOfDirectory(atPath: destination.path).isEmpty)
    }
    func testSelectedUnsupportedFilesAreCountedAndNotCopied() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let destination = root.appendingPathComponent("destination", isDirectory: true)
        try manager.createDirectory(at: destination, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let notes = root.appendingPathComponent("notes.txt")
        let audio = root.appendingPathComponent("book.M4B")
        let reserved = root.appendingPathComponent(".import-hidden.mp3")
        try Data([1]).write(to: notes)
        try Data([2]).write(to: audio)
        try Data([3]).write(to: reserved)
        let report = AudioImportWorker.copyFiles([notes, audio, reserved], destination: destination, renameDuplicates: false)
        XCTAssertEqual(report.unsupported, 1)
        XCTAssertEqual(report.imported, 1)
        XCTAssertEqual(report.skipped, 1)
        XCTAssertFalse(manager.fileExists(atPath: destination.appendingPathComponent("notes.txt").path))
        XCTAssertFalse(manager.fileExists(atPath: destination.appendingPathComponent(".import-hidden.mp3").path))
        XCTAssertTrue(manager.fileExists(atPath: destination.appendingPathComponent("book.M4B").path))
    }
    func testExclusiveTemporaryCreationPreservesExistingFileAndSymlink() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let source = root.appendingPathComponent("source.mp3")
        let existing = root.appendingPathComponent("existing")
        let link = root.appendingPathComponent("link")
        try Data([1]).write(to: source)
        try Data([2, 3]).write(to: existing)
        try manager.createSymbolicLink(at: link, withDestinationURL: existing)
        var created = false
        XCTAssertThrowsError(try AudioImportWorker.copyBounded(from: source, to: existing, onCreated: { created = true }))
        XCTAssertFalse(created)
        XCTAssertEqual(try Data(contentsOf: existing), Data([2, 3]))
        XCTAssertThrowsError(try AudioImportWorker.copyBounded(from: source, to: link, onCreated: { created = true }))
        XCTAssertFalse(created)
        XCTAssertEqual(try Data(contentsOf: existing), Data([2, 3]))
        XCTAssertEqual(try manager.destinationOfSymbolicLink(atPath: link.path), existing.path)
    }

    func testCopyRejectsReplacementWithSameSizeAndModificationTime() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let source = root.appendingPathComponent("source.mp3")
        let replacement = root.appendingPathComponent("replacement.mp3")
        let partial = root.appendingPathComponent("partial")
        try Data(repeating: 1, count: 1_048_580).write(to: source)
        try Data(repeating: 2, count: 1_048_580).write(to: replacement)
        let date = try XCTUnwrap(try manager.attributesOfItem(atPath: source.path)[.modificationDate] as? Date)
        try manager.setAttributes([.modificationDate: date], ofItemAtPath: replacement.path)
        var replaced = false
        var replacementError: Error?
        XCTAssertThrowsError(try AudioImportWorker.copyBounded(from: source, to: partial) {
            guard !replaced else { return }
            replaced = true
            do { try manager.removeItem(at: source); try manager.moveItem(at: replacement, to: source) }
            catch { replacementError = error }
        }) { error in
            guard let failure = error as? AudioImportWorker.CopyFailure, case .changed = failure else { return XCTFail("Expected changed source") }
        }
        XCTAssertTrue(replaced)
        XCTAssertNil(replacementError)
        XCTAssertEqual(try Data(contentsOf: source).first, 2)
    }
    func testSourceSwappedForSymlinkBeforeOpenIsRejected() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let source = root.appendingPathComponent("source.mp3")
        let other = root.appendingPathComponent("other.mp3")
        let partial = root.appendingPathComponent("partial")
        try Data([1, 2]).write(to: source)
        try Data([8, 9]).write(to: other)
        var swapError: Error?
        XCTAssertThrowsError(try AudioImportWorker.copyBounded(from: source, to: partial, onCreated: {
            do {
                try manager.removeItem(at: source)
                try manager.createSymbolicLink(at: source, withDestinationURL: other)
            } catch { swapError = error }
        }))
        XCTAssertNil(swapError)
        XCTAssertEqual(try Data(contentsOf: other), Data([8, 9]))
        XCTAssertEqual(try Data(contentsOf: partial), Data())
    }

    func testSourceSwappedForDifferentRegularFileBeforeOpenIsRejected() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let source = root.appendingPathComponent("source.mp3")
        let replacement = root.appendingPathComponent("replacement.mp3")
        let partial = root.appendingPathComponent("partial")
        try Data([1, 2]).write(to: source)
        try Data([8, 9]).write(to: replacement)
        var swapError: Error?
        XCTAssertThrowsError(try AudioImportWorker.copyBounded(from: source, to: partial, onCreated: {
            do { try manager.removeItem(at: source); try manager.moveItem(at: replacement, to: source) }
            catch { swapError = error }
        }))
        XCTAssertNil(swapError)
        XCTAssertEqual(try Data(contentsOf: source), Data([8, 9]))
        XCTAssertEqual(try Data(contentsOf: partial), Data())
    }

}
