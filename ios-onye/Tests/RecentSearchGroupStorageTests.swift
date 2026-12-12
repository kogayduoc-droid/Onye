import XCTest
@testable import Onye

final class RecentSearchGroupStorageTests: XCTestCase {
    private func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let suite = "org.example.onye.recentgroups-tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try body(defaults)
    }

    func testRoundTripKeepsUnknownDistinctAndPlaylistIdentity() throws {
        let groups: [RecentSearchGroup] = [
            .artist(.unknown), .artist(.known("Nghệ sĩ không rõ")),
            .album(AlbumGroupKey(name: nil, artist: nil)),
            .album(AlbumGroupKey(name: "Album không rõ", artist: "A")), .playlist(UUID())
        ]
        XCTAssertEqual(RecentSearchGroupStorage.decode(try XCTUnwrap(RecentSearchGroupStorage.encode(groups))), groups)
    }
    func testOptionalWriteUpdateDisableAndConflict() throws {
        try withDefaults { defaults in
            let first: [RecentSearchGroup] = [.artist(.known("A"))]
            let second: [RecentSearchGroup] = [.playlist(UUID()), .artist(.known("A"))]
            XCTAssertEqual(RecentSearchGroupStorage.read(defaults), .session)
            XCTAssertTrue(RecentSearchGroupStorage.write(first, expected: .session, defaults: defaults))
            XCTAssertFalse(RecentSearchGroupStorage.write(second, expected: .session, defaults: defaults))
            XCTAssertEqual(RecentSearchGroupStorage.read(defaults), .saved(first))
            XCTAssertTrue(RecentSearchGroupStorage.write(second, expected: .saved(first), defaults: defaults))
            XCTAssertFalse(RecentSearchGroupStorage.disable(expected: first, defaults: defaults))
            XCTAssertTrue(RecentSearchGroupStorage.disable(expected: second, defaults: defaults))
            XCTAssertEqual(RecentSearchGroupStorage.read(defaults), .session)
        }
    }
    func testMalformedVersionKindsAndDuplicateEntriesAreNotLoaded() {
        func decode(_ json: String) -> [RecentSearchGroup]? { RecentSearchGroupStorage.decode(Data(json.utf8)) }
        XCTAssertNil(decode("{\"version\":2,\"entries\":[]}"))
        XCTAssertNil(decode("{\"version\":1,\"entries\":[{\"kind\":\"server\"}]}"))
        XCTAssertNil(decode("{\"version\":1,\"entries\":[{\"kind\":\"playlist\"}]}"))
        XCTAssertNil(decode("{\"version\":1,\"entries\":[{\"kind\":\"artist\"},{\"kind\":\"artist\"}]}"))
        XCTAssertNil(RecentSearchGroupStorage.decode(Data(repeating: 0, count: RecentSearchGroupStorage.maximumBytes + 1)))
    }
    func testInvalidStateNotOverwrittenAndSnapshotMustMatch() throws {
        try withDefaults { defaults in
            defaults.set("broken", forKey: RecentSearchGroupStorage.key)
            XCTAssertEqual(RecentSearchGroupStorage.read(defaults), .invalid)
            XCTAssertFalse(RecentSearchGroupStorage.write([], expected: .session, defaults: defaults))
            let before = try XCTUnwrap(RecentSearchGroupStorage.storedSnapshot(defaults))
            defaults.set("changed", forKey: RecentSearchGroupStorage.key)
            XCTAssertFalse(RecentSearchGroupStorage.discardStored(before, defaults: defaults))
            let after = try XCTUnwrap(RecentSearchGroupStorage.storedSnapshot(defaults))
            XCTAssertTrue(RecentSearchGroupStorage.discardStored(after, defaults: defaults))
            XCTAssertEqual(RecentSearchGroupStorage.read(defaults), .session)
        }
    }
    func testEncodingRejectsInvalidAndTooManyGroups() {
        XCTAssertNil(RecentSearchGroupStorage.encode([.artist(.known(""))]))
        XCTAssertNil(RecentSearchGroupStorage.encode([.artist(.unknown), .artist(.unknown)]))
        let groups = (0...30).map { RecentSearchGroup.artist(.known("\($0)")) }
        XCTAssertNil(RecentSearchGroupStorage.encode(groups))
    }
}
