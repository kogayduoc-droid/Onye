import Foundation
import XCTest
@testable import Onye

final class AudioSharePolicyTests: XCTestCase {
    func testOnlyManagedAvailableRegularLocalFiles() throws {
        let manager = FileManager.default
        let root = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try manager.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: root) }
        let local = root.appendingPathComponent("song.mp3")
        try Data([0]).write(to: local)
        XCTAssertEqual(AudioSharePolicy.validURL(candidate: local, folder: root, isLocal: true, available: ["song.mp3"]), local.standardizedFileURL)
        XCTAssertNil(AudioSharePolicy.validURL(candidate: local, folder: root, isLocal: false, available: ["song.mp3"]))
        XCTAssertNil(AudioSharePolicy.validURL(candidate: local, folder: root, isLocal: true, available: []))
        XCTAssertNil(AudioSharePolicy.validURL(candidate: URL(fileURLWithPath: "/tmp/song.mp3"), folder: root, isLocal: true, available: ["song.mp3"]))
        let link = root.appendingPathComponent("link.mp3")
        try manager.createSymbolicLink(at: link, withDestinationURL: local)
        XCTAssertNil(AudioSharePolicy.validURL(candidate: link, folder: root, isLocal: true, available: ["link.mp3"]))
        let remote = try XCTUnwrap(URL(string: "https://example.com/song.mp3?token=secret"))
        XCTAssertNil(AudioSharePolicy.validURL(candidate: remote, folder: root, isLocal: false, available: ["song.mp3"]))
    }
}
