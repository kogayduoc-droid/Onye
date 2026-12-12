import Foundation
import XCTest
@testable import Onye

final class BackupRestorePreviewTests: XCTestCase {
    func testCountsUniqueMissingReferences() {
        let list = LocalPlaylist(id: UUID(), name: "Mix", trackIDs: ["local.mp3", "missing.mp3"])
        let backup = LibraryBackup(version: 1, playlists: [list], favorites: ["missing.mp3", "second.mp3"],
            recentIDs: ["local.mp3"], offlineInfo: [:], lyrics: ["onye.lrc.sample": "text"], lyricOffsets: [:])
        let preview = BackupRestorePreview.make(from: backup, availableIDs: ["local.mp3"])
        XCTAssertEqual(preview.playlists, 1)
        XCTAssertEqual(preview.favorites, 2)
        XCTAssertEqual(preview.lyricEntries, 1)
        XCTAssertEqual(preview.missingLocalFiles, 2)
    }
    func testReaderRejectsEmptyFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try Data().write(to: url)
        XCTAssertThrowsError(try BackupFileReader.read(url)) { error in
            guard let failure = error as? BackupFileReader.Failure, case .empty = failure else { return XCTFail("Expected empty") }
        }
    }
    func testReaderLoadsValidBackup() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let backup = LibraryBackup(version: 1, playlists: [], favorites: ["song.mp3"], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:])
        try JSONEncoder().encode(backup).write(to: url)
        XCTAssertEqual(try BackupFileReader.read(url).favorites, ["song.mp3"])
    }
}
