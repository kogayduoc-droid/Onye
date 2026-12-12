import Foundation
import XCTest
@testable import Onye

final class SavedSessionRemovalTests: XCTestCase {
    func testOnlyRemovesSessionThatWasConfirmed() throws {
        let suite = "onye.session.tests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data([1]), forKey: SavedSessionRemoval.key)
        let expected = try XCTUnwrap(SavedSessionRemoval.token(in: defaults))
        defaults.set(Data([2]), forKey: SavedSessionRemoval.key)
        XCTAssertFalse(SavedSessionRemoval.remove(expected: expected, in: defaults))
        XCTAssertEqual(defaults.data(forKey: SavedSessionRemoval.key), Data([2]))
        let newToken = try XCTUnwrap(SavedSessionRemoval.token(in: defaults))
        XCTAssertTrue(SavedSessionRemoval.remove(expected: newToken, in: defaults))
        XCTAssertNil(defaults.object(forKey: SavedSessionRemoval.key))
    }
    func testMalformedValueCanStillBeCleared() throws {
        let suite = "onye.session.tests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("corrupt", forKey: SavedSessionRemoval.key)
        let token = try XCTUnwrap(SavedSessionRemoval.token(in: defaults))
        XCTAssertTrue(SavedSessionRemoval.remove(expected: token, in: defaults))
    }
}
