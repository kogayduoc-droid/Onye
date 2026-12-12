import XCTest
@testable import Onye

final class PlaylistMissingAuditTests: XCTestCase {
    func testSnapshotCountsReferencesAndUniqueNames() throws {
        let id = UUID()
        let lists = [LocalPlaylist(id: id, name: "Mix", trackIDs: ["ok", "lost", "lost2"]),
                     LocalPlaylist(id: UUID(), name: "B", trackIDs: ["lost"])]
        let result = try XCTUnwrap(PlaylistMissingAudit.make(playlists: lists, available: ["ok"], now: Date(timeIntervalSince1970: 0)))
        XCTAssertEqual(result.scannedPlaylists, 2)
        XCTAssertEqual(result.scannedReferences, 4)
        XCTAssertEqual(result.missingReferences, 3)
        XCTAssertEqual(result.uniqueMissing, 2)
        XCTAssertEqual(result.groups.first?.id, id)
        XCTAssertEqual(result.groups.first?.missing, ["lost", "lost2"])
    }
    func testRejectsTooManyWithoutPartialResult() {
        let list = LocalPlaylist(id: UUID(), name: "A", trackIDs: Array(repeating: "missing", count: PlaylistMissingAudit.maximumMissing + 1))
        XCTAssertNil(PlaylistMissingAudit.make(playlists: [list], available: []))
        let lists = (0..<5).map { _ in LocalPlaylist(id: UUID(), name: "A", trackIDs: Array(repeating: "ok", count: 50_000)) }
        XCTAssertNil(PlaylistMissingAudit.make(playlists: lists, available: ["ok"]))
    }
    func testCSVQuotesAndNeutralizesSpreadsheetFormulas() throws {
        let list = LocalPlaylist(id: UUID(), name: "=evil", trackIDs: ["+song,\"x\""])
        let snapshot = try XCTUnwrap(PlaylistMissingAudit.make(playlists: [list], available: []))
        let data = try XCTUnwrap(PlaylistMissingAudit.csv(snapshot))
        XCTAssertEqual(Array(data.prefix(3)), [0xef, 0xbb, 0xbf])
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(text.contains("\"'=evil\""))
        XCTAssertTrue(text.contains("\"'+song,\"\"x\"\"\""))
    }
    func testNoMissing() throws {
        let result = try XCTUnwrap(PlaylistMissingAudit.make(playlists: [], available: []))
        XCTAssertTrue(result.groups.isEmpty)
        XCTAssertEqual(result.uniqueMissing, 0)
        XCTAssertNotNil(PlaylistMissingAudit.csv(result))
    }
}
