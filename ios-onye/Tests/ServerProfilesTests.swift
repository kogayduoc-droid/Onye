import Foundation
import XCTest
@testable import Onye

final class ServerProfilesTests: XCTestCase {
    private func profile(id: UUID = UUID(), name: String = "Máy nhà", server: String = "https://music.example.org", username: String = "user") -> ServerProfile {
        ServerProfile(id: id, name: name, server: server, username: username)
    }
    func testValidationAndDuplicates() {
        let valid = profile()
        XCTAssertTrue(ServerProfilePolicy.valid([valid]))
        XCTAssertFalse(ServerProfilePolicy.valid([valid, valid]))
        XCTAssertFalse(profile(name: " ").isValid)
        XCTAssertFalse(profile(server: "http://example.org").isValid)
        XCTAssertFalse(profile(server: "https://user:password@example.org").isValid)
        XCTAssertFalse(profile(server: "https://example.org/?token=secret").isValid)
        XCTAssertFalse(profile(username: " user ").isValid)
        XCTAssertFalse(ServerProfilePolicy.valid((0...20).map { _ in profile() }))
    }
    func testMetadataEncodingContainsNoPasswordField() throws {
        let value = profile()
        let data = try JSONEncoder().encode(value)
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertFalse(text.contains("password"))
        XCTAssertEqual(try JSONDecoder().decode(ServerProfile.self, from: data), value)
    }
}
