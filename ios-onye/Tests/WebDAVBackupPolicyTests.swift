import XCTest
@testable import Onye

final class WebDAVBackupPolicyTests: XCTestCase {
    func testHTTPSOnlyAndNoCredentialsInURL() {
        XCTAssertNil(WebDAVBackupPolicy.connection(address: "http://example.com/dav", username: "u", password: "p"))
        XCTAssertNil(WebDAVBackupPolicy.connection(address: "https://u:p@example.com/dav", username: "u", password: "p"))
        XCTAssertNil(WebDAVBackupPolicy.connection(address: "https://example.com/dav?token=x", username: "u", password: "p"))
        XCTAssertNil(WebDAVBackupPolicy.connection(address: "https://example.com/dav#fragment", username: "u", password: "p"))
        XCTAssertNil(WebDAVBackupPolicy.connection(address: "https://example.com/dav", username: "a:b", password: "p"))
        XCTAssertNil(WebDAVBackupPolicy.connection(address: "https://example.com/dav", username: "a\n", password: "p"))
        XCTAssertNotNil(WebDAVBackupPolicy.connection(address: "https://example.com/dav", username: "u", password: "p"))
    }
    func testFilenameAndConditionalPut() throws {
        let connection = try XCTUnwrap(WebDAVBackupPolicy.connection(address: "https://example.com/dav/folder/", username: "u", password: "p"))
        let name = WebDAVBackupPolicy.filename(UUID())
        XCTAssertTrue(WebDAVBackupPolicy.validFilename(name))
        XCTAssertFalse(WebDAVBackupPolicy.validFilename("../" + name))
        XCTAssertFalse(WebDAVBackupPolicy.validFilename(name.uppercased()))
        let request = try XCTUnwrap(WebDAVBackupPolicy.request(connection: connection, filename: name, method: "PUT", data: Data("{}".utf8)))
        XCTAssertEqual(request.value(forHTTPHeaderField: "If-None-Match"), "*")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Basic dTpw")
        XCTAssertEqual(request.url?.path, "/dav/folder/" + name)
        XCTAssertNil(WebDAVBackupPolicy.request(connection: connection, filename: name, method: "PUT", data: Data()))
        XCTAssertNil(WebDAVBackupPolicy.request(connection: connection, filename: name, method: "DELETE"))
        let get = try XCTUnwrap(WebDAVBackupPolicy.request(connection: connection, filename: name, method: "GET"))
        XCTAssertNil(get.httpBody)
    }
    func testTransferRejectsInvalidRequestsBeforeNetwork() async {
        var request = URLRequest(url: URL(string: "https://example.invalid/backup")!)
        request.httpMethod = "PUT"
        request.httpBody = Data("{}".utf8)
        do { try await WebDAVPutTransfer().start(request); XCTFail("Expected conditional header") }
        catch WebDAVPutTransfer.Failure.invalid { }
        catch { XCTFail("Unexpected error") }
        request.httpMethod = "POST"
        do { _ = try await BoundedDownload(maximum: 100) { _, _ in }.start(request: request); XCTFail("Expected GET") }
        catch BoundedDownload.Failure.invalidRequest { }
        catch { XCTFail("Unexpected error") }
    }
    func testRejectLargeData() throws {
        let c = try XCTUnwrap(WebDAVBackupPolicy.connection(address: "https://example.com/", username: "u", password: "p"))
        let body = Data(count: WebDAVBackupPolicy.maximumBackupBytes + 1)
        XCTAssertNil(WebDAVBackupPolicy.request(connection: c, filename: WebDAVBackupPolicy.filename(UUID()), method: "PUT", data: body))
    }
}
