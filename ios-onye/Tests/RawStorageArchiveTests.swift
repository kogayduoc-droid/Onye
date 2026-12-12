import Foundation
import XCTest
@testable import Onye

final class RawStorageArchiveTests: XCTestCase {
    func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "onye.raw.archive." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }
    func testExportPreservesCorruptSelectedValuesAndExcludesCredentials() throws {
        try withDefaults { defaults in
            defaults.set("not a playlist JSON", forKey: "onye.playlists")
            defaults.set(Data([1, 2, 3]), forKey: "onye.bookmarks")
            defaults.set("lyrics", forKey: "onye.lrc.dGVzdA==")
            defaults.set("do-not-export", forKey: "onye.server.password")
            let data = try RawStorageArchive.make(defaults: defaults, now: Date(timeIntervalSince1970: 0))
            let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any])
            XCTAssertEqual(plist["format"] as? String, "onye-raw-storage-v1")
            let values = try XCTUnwrap(plist["values"] as? [String: Any])
            XCTAssertEqual(values["onye.playlists"] as? String, "not a playlist JSON")
            XCTAssertEqual(values["onye.bookmarks"] as? Data, Data([1, 2, 3]))
            XCTAssertEqual(values["onye.lrc.dGVzdA=="] as? String, "lyrics")
            XCTAssertNil(values["onye.server.password"])
        }
    }
    func testRejectsOversizedValuesWithoutModifyingThem() throws {
        try withDefaults { defaults in
            let data = Data(repeating: 7, count: RawStorageArchive.maximumBytes + 1)
            defaults.set(data, forKey: "onye.playlists")
            XCTAssertThrowsError(try RawStorageArchive.make(defaults: defaults))
            XCTAssertEqual(defaults.data(forKey: "onye.playlists")?.count, data.count)
        }
    }
}
