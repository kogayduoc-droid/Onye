import Foundation
import XCTest
@testable import Onye

final class LocalPlayCountsTests: XCTestCase {
    func testIncrementRankAndLimit() {
        var counts = ["a.mp3": 1, "b.mp3": 2]
        LocalPlayCounts.increment("a.mp3", counts: &counts)
        LocalPlayCounts.increment("c.mp3", counts: &counts)
        XCTAssertEqual(counts["a.mp3"], 2)
        XCTAssertEqual(LocalPlayCounts.rankedIDs(available: ["c.mp3", "b.mp3", "a.mp3", "never.mp3"], counts: counts), ["a.mp3", "b.mp3", "c.mp3"])
        counts["a.mp3"] = LocalPlayCounts.maximumCount
        LocalPlayCounts.increment("a.mp3", counts: &counts)
        XCTAssertEqual(counts["a.mp3"], LocalPlayCounts.maximumCount)
    }
    func testRejectInvalidCountsAndIDs() {
        XCTAssertTrue(LocalPlayCounts.valid([:]))
        XCTAssertTrue(LocalPlayCounts.valid(["a.mp3": 1]))
        XCTAssertFalse(LocalPlayCounts.valid(["": 1]))
        XCTAssertFalse(LocalPlayCounts.valid(["a.mp3": -1]))
        XCTAssertFalse(LocalPlayCounts.valid(["a.mp3": LocalPlayCounts.maximumCount + 1]))
    }
    func testOldBackupDoesNotRequirePlayCounts() throws {
        let text = #"{"version":1,"playlists":[],"favorites":[],"recentIDs":[],"offlineInfo":{},"lyrics":{},"lyricOffsets":{}}"#
        let backup = try JSONDecoder().decode(LibraryBackup.self, from: Data(text.utf8))
        XCTAssertNil(backup.playCounts)
        XCTAssertTrue(backup.isValid())
    }
    func testBackupRejectsBadCounts() {
        let backup = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:], playCounts: ["song": 0])
        XCTAssertFalse(backup.isValid())
    }
    func testListenFiltersUseRecordedCountsOnly() {
        XCTAssertTrue(LocalListenFilter.all.matches(count: 0))
        XCTAssertTrue(LocalListenFilter.all.matches(count: 3))
        XCTAssertFalse(LocalListenFilter.recorded.matches(count: 0))
        XCTAssertTrue(LocalListenFilter.recorded.matches(count: 1))
        XCTAssertTrue(LocalListenFilter.unrecorded.matches(count: 0))
        XCTAssertFalse(LocalListenFilter.unrecorded.matches(count: 1))
    }
    func testLastListenValidationAndRecording() {
        var values: [String: Double] = [:]
        LocalLastListens.record("a.mp3", at: 1_700_000_000, values: &values)
        XCTAssertEqual(values["a.mp3"], 1_700_000_000)
        LocalLastListens.record("a.mp3", at: .infinity, values: &values)
        LocalLastListens.record("", at: 1, values: &values)
        XCTAssertEqual(values.count, 1)
        XCTAssertTrue(LocalLastListens.valid(values))
        XCTAssertFalse(LocalLastListens.valid(["song": .nan]))
        XCTAssertFalse(LocalLastListens.valid(["song": -1]))
        XCTAssertFalse(LocalLastListens.valid(["song": LocalLastListens.maximumTimestamp + 1]))
    }
    func testLastListenBackupCompatibilityAndValidation() throws {
        let json = #"{"version":1,"playlists":[],"favorites":[],"recentIDs":[],"offlineInfo":{},"lyrics":{},"lyricOffsets":{}}"#
        let old = try JSONDecoder().decode(LibraryBackup.self, from: Data(json.utf8))
        XCTAssertNil(old.lastListens)
        let backup = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:], lastListens: ["a.mp3": 123])
        XCTAssertTrue(backup.isValid())
        let decoded = try JSONDecoder().decode(LibraryBackup.self, from: JSONEncoder().encode(backup))
        XCTAssertEqual(decoded.lastListens?["a.mp3"], 123)
        let bad = LibraryBackup(version: 1, playlists: [], favorites: [], recentIDs: [], offlineInfo: [:], lyrics: [:], lyricOffsets: [:], lastListens: ["a.mp3": -1])
        XCTAssertFalse(bad.isValid())
    }
    func testSelectedStatisticsRemovalPreservesOtherData() {
        let plan = LocalStatisticsPolicy.remove(ids: ["a", "missing", "a", "timeOnly"], counts: ["a": 3, "b": 5], lastListens: ["a": 100, "b": 200, "timeOnly": 300])
        XCTAssertEqual(plan.counts, ["b": 5])
        XCTAssertEqual(plan.lastListens, ["b": 200])
        XCTAssertEqual(plan.removed, 2)
        XCTAssertEqual(plan.skipped, 2)
        XCTAssertEqual(plan.overLimit, 0)
    }
    func testSelectedStatisticsRemovalLimit() {
        let ids = (0..<1_001).map { "song-\($0)" }
        let counts = Dictionary(uniqueKeysWithValues: ids.map { ($0, 1) })
        let plan = LocalStatisticsPolicy.remove(ids: ids, counts: counts, lastListens: [:])
        XCTAssertEqual(plan.removed, 1_000)
        XCTAssertEqual(plan.overLimit, 1)
        XCTAssertEqual(plan.counts, ["song-1000": 1])
    }
}
