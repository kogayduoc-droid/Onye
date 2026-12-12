import XCTest
@testable import Onye

final class OrphanPlaylistCoversTests: XCTestCase {
    func testOnlyOldUnreferencedCanonicalRegularFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let id = UUID(), now = Date()
        let file = dir.appendingPathComponent(PlaylistCoverStyle.filename(id))
        try Data([1, 2, 3]).write(to: file)
        try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(-8 * 86_400)], ofItemAtPath: file.path)
        let snapshot = try XCTUnwrap(OrphanPlaylistCovers.candidate(file, referenced: [], now: now))
        XCTAssertNil(OrphanPlaylistCovers.candidate(file, referenced: [id], now: now))
        XCTAssertNil(OrphanPlaylistCovers.candidate(file, referenced: [], now: now.addingTimeInterval(-3 * 86_400)))
        XCTAssertEqual(try OrphanPlaylistCovers.scan(directory: dir, referenced: [], now: now).files, [snapshot])
        try Data([1, 2, 3, 4]).write(to: file)
        XCTAssertThrowsError(try OrphanPlaylistCovers.remove(snapshot, directory: dir, now: now))
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }
    func testRejectsNonCanonicalOrOutsideName() throws {
        let id = UUID()
        let fake = OrphanPlaylistCover(playlistID: id, filename: "../bad.jpg", size: 0, modified: Date())
        XCTAssertThrowsError(try OrphanPlaylistCovers.remove(fake, directory: FileManager.default.temporaryDirectory))
    }
}
