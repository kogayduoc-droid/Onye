import XCTest
@testable import Onye

final class WebDAVProfileTests: XCTestCase {
    func profile(name: String = "Server", address: String = "https://example.com/dav", username: String = "user") -> WebDAVProfile {
        WebDAVProfile(id: UUID(), name: name, address: address, username: username)
    }
    func testProfileValidationAndLimits() {
        XCTAssertTrue(profile().isValid)
        XCTAssertFalse(profile(name: "  ").isValid)
        XCTAssertFalse(profile(name: " leading").isValid)
        XCTAssertFalse(profile(name: "line\nbreak").isValid)
        XCTAssertFalse(profile(address: "http://example.com").isValid)
        XCTAssertFalse(profile(address: "https://u:p@example.com").isValid)
        XCTAssertFalse(profile(username: "u:p").isValid)
        let item = profile()
        XCTAssertFalse(WebDAVProfilePolicy.valid([item, item]))
        XCTAssertFalse(WebDAVProfilePolicy.valid((0...20).map { _ in profile() }))
    }
    func testJSONContainsNoPassword() throws {
        let p = profile()
        let data = try JSONEncoder().encode(p)
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertFalse(text.contains("password"))
        XCTAssertEqual(try JSONDecoder().decode(WebDAVProfile.self, from: data), p)
    }
}
