import XCTest
@testable import Onye

final class WebDAVMutationPolicyTests: XCTestCase {
    func testStrongETagRejectsWeakAndInjection() {
        XCTAssertEqual(WebDAVMutationPolicy.strongETag("\"abc\""), "\"abc\"")
        XCTAssertEqual(WebDAVMutationPolicy.strongETag("\"\""), "\"\"")
        XCTAssertNil(WebDAVMutationPolicy.strongETag("W/\"abc\""))
        XCTAssertNil(WebDAVMutationPolicy.strongETag("*"))
        XCTAssertNil(WebDAVMutationPolicy.strongETag("\"a\"\r\nX: bad"))
        XCTAssertNil(WebDAVMutationPolicy.strongETag("\"a\", \"b\""))
        XCTAssertNil(WebDAVMutationPolicy.strongETag(String(repeating: "x", count: 513)))
    }
    func testRequestsOnlyFixedFolderAndNamedBackupWithETag() throws {
        let c = try XCTUnwrap(WebDAVBackupPolicy.connection(address: "https://example.com/dav/", username: "u", password: "p"))
        let name = WebDAVBackupPolicy.filename(UUID())
        let mkdir = try XCTUnwrap(WebDAVMutationPolicy.request(connection: c, method: "MKCOL"))
        XCTAssertEqual(mkdir.url?.lastPathComponent, "Onye Backups")
        let head = try XCTUnwrap(WebDAVMutationPolicy.request(connection: c, method: "HEAD", filename: name))
        XCTAssertEqual(head.value(forHTTPHeaderField: "Cache-Control"), "no-cache")
        XCTAssertNil(WebDAVMutationPolicy.request(connection: c, method: "DELETE", filename: name))
        XCTAssertNil(WebDAVMutationPolicy.request(connection: c, method: "DELETE", filename: "../" + name, etag: "\"v1\""))
        let deletion = try XCTUnwrap(WebDAVMutationPolicy.request(connection: c, method: "DELETE", filename: name, etag: "\"v1\""))
        XCTAssertEqual(deletion.value(forHTTPHeaderField: "If-Match"), "\"v1\"")
        XCTAssertEqual(deletion.value(forHTTPHeaderField: "Authorization"), "Basic dTpw")
    }
    func testInvalidRequestRejectedBeforeNetwork() async {
        var request = URLRequest(url: URL(string: "https://example.invalid/x")!)
        request.httpMethod = "DELETE"
        do { _ = try await WebDAVControlTransfer().start(request); XCTFail("Expected rejection") }
        catch WebDAVControlTransfer.Failure.invalid { }
        catch { XCTFail("Unexpected error") }
    }
}
