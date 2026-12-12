import Foundation
import XCTest
@testable import Onye

final class PlaylistPossibleDuplicatesTests: XCTestCase {
    private let id = UUID()
    private var items: [PlaylistDuplicateItem] {
        [PlaylistDuplicateItem(id: "one.mp3", title: "Đêm  Mưa", artist: "Ca Sĩ"),
         PlaylistDuplicateItem(id: "two.mp3", title: "dem mua", artist: "ca si"),
         PlaylistDuplicateItem(id: "live.mp3", title: "Đêm Mưa (Live)", artist: "Ca Sĩ"),
         PlaylistDuplicateItem(id: "unknown.mp3", title: "Đêm Mưa", artist: nil)]
    }
    func testGroupsByNormalizedTitleAndArtistWithoutStrippingVersion() throws {
        let ids = ["one.mp3", "missing.mp3", "two.mp3", "live.mp3", "unknown.mp3"]
        let scan = try XCTUnwrap(PlaylistPossibleDuplicates.scan(playlistID: id, ids: ids, items: items))
        XCTAssertEqual(scan.groups.count, 1)
        XCTAssertEqual(scan.groups[0].items.map(\.id), ["one.mp3", "two.mp3"])
        XCTAssertEqual(scan.missingCount, 1)
        XCTAssertEqual(scan.skippedMetadata, 1)
    }
    func testSelectionMustBeExplicitAndLeaveOneInEachGroup() throws {
        let scan = try XCTUnwrap(PlaylistPossibleDuplicates.scan(playlistID: id, ids: items.map(\.id), items: items))
        XCTAssertNil(PlaylistPossibleDuplicates.removal(scan: scan, selected: []))
        XCTAssertNil(PlaylistPossibleDuplicates.removal(scan: scan, selected: ["one.mp3", "two.mp3"]))
        XCTAssertNil(PlaylistPossibleDuplicates.removal(scan: scan, selected: ["live.mp3"]))
        XCTAssertNotNil(PlaylistPossibleDuplicates.removal(scan: scan, selected: ["two.mp3"]))
    }
    func testConfirmationRejectsPlaylistOrMetadataChanges() throws {
        let ids = items.map(\.id)
        let scan = try XCTUnwrap(PlaylistPossibleDuplicates.scan(playlistID: id, ids: ids, items: items))
        let plan = try XCTUnwrap(PlaylistPossibleDuplicates.removal(scan: scan, selected: ["two.mp3"]))
        XCTAssertTrue(PlaylistPossibleDuplicates.stillValid(plan, current: scan))
        let changedOrder = try XCTUnwrap(PlaylistPossibleDuplicates.scan(playlistID: id, ids: Array(ids.reversed()), items: items))
        XCTAssertFalse(PlaylistPossibleDuplicates.stillValid(plan, current: changedOrder))
        var changedItems = items
        changedItems[1] = PlaylistDuplicateItem(id: "two.mp3", title: "Another", artist: "ca si")
        let changed = try XCTUnwrap(PlaylistPossibleDuplicates.scan(playlistID: id, ids: ids, items: changedItems))
        XCTAssertFalse(PlaylistPossibleDuplicates.stillValid(plan, current: changed))
        XCTAssertFalse(PlaylistPossibleDuplicates.stillValid(plan, current: nil))
    }
    func testRejectsDuplicateIDsAndMalformedInput() {
        XCTAssertNil(PlaylistPossibleDuplicates.scan(playlistID: id, ids: ["x", "x"], items: []))
        let tooMany = (0...PlaylistPossibleDuplicates.maximumTracks).map { "\($0).mp3" }
        XCTAssertNil(PlaylistPossibleDuplicates.scan(playlistID: id, ids: tooMany, items: []))
        XCTAssertNil(PlaylistPossibleDuplicates.scan(playlistID: id, ids: ["x"], items: [PlaylistDuplicateItem(id: "y", title: "A", artist: "B")]))
    }
}
