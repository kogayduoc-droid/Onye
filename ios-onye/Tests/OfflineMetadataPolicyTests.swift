import XCTest
@testable import Onye

final class OfflineMetadataPolicyTests: XCTestCase {
    func testLimitsBytesWithoutSplittingCharacters() {
        let info = OfflineTrackInfo(title: String(repeating: "🎵", count: 600), artist: String(repeating: "é", count: 1200), album: nil, sourceKey: "key", genre: "Pop")
        let result = OfflineMetadataPolicy.sanitize(info)
        XCTAssertLessThanOrEqual(result.title.utf8.count, 2_000)
        XCTAssertLessThanOrEqual(result.artist?.utf8.count ?? 0, 2_000)
        XCTAssertEqual(result.sourceKey, "key")
        XCTAssertNil(result.album)
        XCTAssertEqual(result.genre, "Pop")
    }
}
