import Foundation
import XCTest
@testable import Onye

final class DuplicateAudioScannerTests: XCTestCase {
    func testFindsExactBytesNotMerelySameSize() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let entries: [(String, [UInt8])] = [("a.mp3", [1, 2, 3]), ("b.mp3", [1, 2, 3]), ("c.mp3", [1, 2, 4]), ("d.mp3", [9])]
        let files = try entries.map { name, bytes -> DuplicateAudioFile in
            let url = root.appendingPathComponent(name)
            try Data(bytes).write(to: url)
            return DuplicateAudioFile(id: name, url: url)
        }
        let result = DuplicateAudioScanner.scan(files, cancellation: ImportCancellation())
        XCTAssertEqual(result.groups.count, 1)
        XCTAssertEqual(result.groups.first?.filenames, ["a.mp3", "b.mp3"])
        XCTAssertEqual(result.hashed, 3)
        XCTAssertEqual(result.checked, 4)
        XCTAssertFalse(result.cancelled)
    }
    func testSourceModifiedAfterSizeScanIsNotReportedAsDuplicate() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let urls = ["a", "b"].map { root.appendingPathComponent($0) }
        for url in urls { try Data([1, 2, 3]).write(to: url) }
        let files = urls.map { DuplicateAudioFile(id: $0.lastPathComponent, url: $0) }
        let result = DuplicateAudioScanner.scan(files, cancellation: ImportCancellation()) { done, _ in
            if done == 1 {
                try? FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1)], ofItemAtPath: urls[1].path)
            }
        }
        XCTAssertTrue(result.groups.isEmpty)
        XCTAssertEqual(result.hashed, 1)
        XCTAssertEqual(result.unreadable, 1)
    }
    func testBudgetAndCancellationNeverDeleteFiles() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let urls = ["a", "b"].map { root.appendingPathComponent($0) }
        for url in urls { try Data([1, 2, 3]).write(to: url) }
        let files = urls.map { DuplicateAudioFile(id: $0.lastPathComponent, url: $0) }
        let limited = DuplicateAudioScanner.scan(files, cancellation: ImportCancellation(), totalLimit: 3)
        XCTAssertEqual(limited.hashed, 1)
        XCTAssertEqual(limited.unprocessed, 1)
        XCTAssertTrue(limited.groups.isEmpty)
        let cancel = ImportCancellation(); cancel.cancel()
        let stopped = DuplicateAudioScanner.scan(files, cancellation: cancel)
        XCTAssertTrue(stopped.cancelled)
        XCTAssertEqual(stopped.unprocessed, 2)
        XCTAssertTrue(urls.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
    }
}
