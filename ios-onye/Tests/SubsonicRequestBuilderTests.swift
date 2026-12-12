import XCTest
@testable import Onye

final class SubsonicRequestBuilderTests: XCTestCase {
    func testRequiresHTTPSAndNoCredentialsInBaseURL() {
        XCTAssertNil(SubsonicRequestBuilder.server(from: "http://example.com"))
        XCTAssertNil(SubsonicRequestBuilder.server(from: "https://u:p@example.com"))
        XCTAssertNil(SubsonicRequestBuilder.server(from: "https://example.com/?x=1"))
        XCTAssertNotNil(SubsonicRequestBuilder.server(from: "https://example.com/music"))
    }
    func testTokenPathAndQueryEncoding() throws {
        let server = try XCTUnwrap(SubsonicRequestBuilder.server(from: "https://example.com/music"))
        let url = try XCTUnwrap(SubsonicRequestBuilder.make(server: server, user: "a&b", password: "password", endpoint: "search3", parameters: [URLQueryItem(name: "query", value: "a & b")], salt: "abcd"))
        XCTAssertEqual(url.path, "/music/rest/search3")
        XCTAssertFalse(url.absoluteString.contains("password"))
        let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(items.first(where: { $0.name == "t" })?.value, "fbed7c8cc83c652c2ddc42fb0111488d")
        XCTAssertEqual(items.first(where: { $0.name == "u" })?.value, "a&b")
        XCTAssertEqual(items.first(where: { $0.name == "query" })?.value, "a & b")
    }
    func testRejectsReservedKeysAndUnsafeEndpoints() throws {
        let server = try XCTUnwrap(SubsonicRequestBuilder.server(from: "https://example.com"))
        XCTAssertNil(SubsonicRequestBuilder.make(server: server, user: "u", password: "p", endpoint: "../bad", parameters: [], salt: "123"))
        XCTAssertNil(SubsonicRequestBuilder.make(server: server, user: "u", password: "p", endpoint: "search3", parameters: [URLQueryItem(name: "t", value: "override")], salt: "123"))
    }
    func testPlaylistMutationParametersAreEncoded() throws {
        let server = try XCTUnwrap(SubsonicRequestBuilder.server(from: "https://example.com"))
        let update = try XCTUnwrap(SubsonicRequestBuilder.make(server: server, user: "u", password: "p", endpoint: "updatePlaylist", parameters: [URLQueryItem(name: "playlistId", value: "id&1"), URLQueryItem(name: "name", value: "Nhạc & bạn")], salt: "123"))
        let updateItems = try XCTUnwrap(URLComponents(url: update, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(updateItems.first(where: { $0.name == "playlistId" })?.value, "id&1")
        XCTAssertEqual(updateItems.first(where: { $0.name == "name" })?.value, "Nhạc & bạn")
        let deletion = try XCTUnwrap(SubsonicRequestBuilder.make(server: server, user: "u", password: "p", endpoint: "deletePlaylist", parameters: [URLQueryItem(name: "id", value: "id&1")], salt: "123"))
        XCTAssertEqual(deletion.path, "/rest/deletePlaylist")
        XCTAssertEqual(URLComponents(url: deletion, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "id" })?.value, "id&1")
    }
}
