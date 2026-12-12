import Foundation
import XCTest
@testable import Onye

final class RestoreUndoBufferTests: XCTestCase {
    private func snapshot(_ favorites: [String]) throws -> Data {
        try JSONEncoder().encode(LibraryBackup(version: 1, playlists: [], favorites: favorites,
            recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:]))
    }

    func testSaveReadAndClear() throws {
        var buffer = RestoreUndoBuffer()
        XCTAssertFalse(buffer.canUndo)
        try buffer.save(snapshot(["song.mp3"]))
        XCTAssertTrue(buffer.canUndo)
        XCTAssertEqual(try buffer.backup()?.favorites, ["song.mp3"])
        buffer.clear()
        XCTAssertFalse(buffer.canUndo)
        XCTAssertNil(try buffer.backup())
    }

    func testInvalidReplacementPreservesExistingSnapshot() throws {
        var buffer = RestoreUndoBuffer()
        try buffer.save(snapshot(["original.mp3"]))
        XCTAssertThrowsError(try buffer.save(Data("invalid".utf8)))
        XCTAssertEqual(try buffer.backup()?.favorites, ["original.mp3"])
    }

    func testSizeLimit() throws {
        var buffer = RestoreUndoBuffer()
        XCTAssertThrowsError(try buffer.save(Data(repeating: 0, count: 10_000_001)))
        XCTAssertFalse(buffer.canUndo)
    }
}
