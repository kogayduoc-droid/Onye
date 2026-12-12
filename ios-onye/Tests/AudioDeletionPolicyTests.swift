import Foundation
import XCTest
@testable import Onye

final class AudioDeletionPolicyTests: XCTestCase {
    func testDeletionModesSeparateFileAndAssociatedData() {
        XCTAssertFalse(AudioDeletionMode.fileOnly.removesAssociatedData)
        XCTAssertTrue(AudioDeletionMode.fileAndAssociatedData.removesAssociatedData)
    }
    func testRejectsReplacedFileEvenWithSameSizeAndModificationDate() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let audio = root.appendingPathComponent("song.mp3")
        let replacement = root.appendingPathComponent("replacement.mp3")
        try Data([1, 2, 3]).write(to: audio)
        let snapshot = try XCTUnwrap(AudioDeletionPolicy.capture(audio, folder: root))
        XCTAssertTrue(AudioDeletionPolicy.matches(snapshot, folder: root))
        try Data([4, 5, 6]).write(to: replacement)
        try manager.setAttributes([.modificationDate: snapshot.modified], ofItemAtPath: replacement.path)
        try manager.removeItem(at: audio)
        try manager.moveItem(at: replacement, to: audio)
        XCTAssertFalse(AudioDeletionPolicy.matches(snapshot, folder: root))
        XCTAssertEqual(try Data(contentsOf: audio), Data([4, 5, 6]))
    }
    func testRejectsMissingSymlinkAndOutsideFile() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let other = root.appendingPathComponent("other", isDirectory: true)
        try manager.createDirectory(at: other, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let audio = root.appendingPathComponent("song.mp3")
        let link = root.appendingPathComponent("link.mp3")
        try Data([1]).write(to: audio)
        try manager.createSymbolicLink(at: link, withDestinationURL: audio)
        XCTAssertNil(AudioDeletionPolicy.capture(link, folder: root))
        XCTAssertNil(AudioDeletionPolicy.capture(audio, folder: other))
        try manager.removeItem(at: audio)
        XCTAssertNil(AudioDeletionPolicy.capture(audio, folder: root))
    }
}
