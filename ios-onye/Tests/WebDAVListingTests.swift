import XCTest
@testable import Onye

final class WebDAVListingTests: XCTestCase {
    let directory = URL(string: "https://example.com/dav/folder")!
    let backupName = "onye-backup-5dfb53e1-ad5b-4db8-a29e-6aee8c24dd56.json"
    func testOnlyExactDirectoryAndOrigin() {
        XCTAssertEqual(WebDAVListingParser.validFilename(href: "/dav/folder/" + backupName, directory: directory), backupName)
        XCTAssertEqual(WebDAVListingParser.validFilename(href: backupName, directory: directory), backupName)
        XCTAssertNil(WebDAVListingParser.validFilename(href: "https://evil.example/dav/folder/" + backupName, directory: directory))
        XCTAssertNil(WebDAVListingParser.validFilename(href: "/dav/other/" + backupName, directory: directory))
        XCTAssertNil(WebDAVListingParser.validFilename(href: "/dav/folder/" + backupName + "?token=x", directory: directory))
        XCTAssertNil(WebDAVListingParser.validFilename(href: "/dav/folder/sub/" + backupName, directory: directory))
        XCTAssertNil(WebDAVListingParser.validFilename(href: "http://example.com/dav/folder/" + backupName, directory: directory))
    }
    func testXMLFilteringAndEntityRejection() throws {
        let xml = """
        <?xml version="1.0"?><d:multistatus xmlns:d="DAV:">
          <d:response><d:href>/dav/folder/\(backupName)</d:href>
            <d:propstat><d:prop><d:resourcetype/><d:getcontentlength>123</d:getcontentlength><d:getlastmodified>Wed, 21 Oct 2015 07:28:00 GMT</d:getlastmodified></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat>
          </d:response>
          <d:response><d:href>https://evil.example/dav/folder/\(backupName)</d:href><d:propstat><d:prop><d:resourcetype/></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>
          <d:response><d:href>/dav/folder/note.txt</d:href></d:response>
        </d:multistatus>
        """
        let list = try XCTUnwrap(WebDAVListingParser.parse(Data(xml.utf8), directory: directory))
        XCTAssertEqual(list.map(\.name), [backupName])
        XCTAssertEqual(list.first?.bytes, 123)
        XCTAssertNotNil(list.first?.modified)
        let evil = "<!DOCTYPE a [<!ENTITY x 'danger'>]><a>&x;</a>"
        XCTAssertNil(WebDAVListingParser.parse(Data(evil.utf8), directory: directory))
        XCTAssertNil(WebDAVListingParser.parse(Data("<wrong/>".utf8), directory: directory))
        XCTAssertNil(WebDAVListingParser.parse(Data(count: WebDAVListingParser.maximumBytes + 1), directory: directory))
    }
    func testRejectsCollectionsAndFailedPropstat() throws {
        let other = "onye-backup-7dfb53e1-ad5b-4db8-a29e-6aee8c24dd56.json"
        let xml = """
        <m:multistatus xmlns:m="DAV:">
          <m:response><m:href>\(backupName)</m:href><m:propstat><m:prop><m:resourcetype><m:collection/></m:resourcetype></m:prop><m:status>HTTP/1.1 200 OK</m:status></m:propstat></m:response>
          <m:response><m:href>\(other)</m:href><m:propstat><m:prop><m:resourcetype/></m:prop><m:status>HTTP/1.1 404 Not Found</m:status></m:propstat></m:response>
        </m:multistatus>
        """
        XCTAssertEqual(try XCTUnwrap(WebDAVListingParser.parse(Data(xml.utf8), directory: directory)).count, 0)
        XCTAssertEqual(WebDAVListingParser.status("HTTP/1.1 200 OK"), 200)
        XCTAssertNil(WebDAVListingParser.status("garbage"))
    }
    func testListingRequestIsDepthOneAndRestricted() throws {
        let c = try XCTUnwrap(WebDAVBackupPolicy.connection(address: directory.absoluteString, username: "u", password: "p"))
        let request = try XCTUnwrap(WebDAVBackupPolicy.listingRequest(connection: c))
        XCTAssertEqual(request.httpMethod, "PROPFIND")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Depth"), "1")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Basic dTpw")
    }
    func testTransferRejectsInvalidRequestWithoutNetwork() async {
        let request = URLRequest(url: URL(string: "https://example.invalid/")!)
        do { _ = try await WebDAVListTransfer().start(request); XCTFail("Expected rejection") }
        catch WebDAVListTransfer.Failure.invalid { }
        catch { XCTFail("Unexpected error") }
    }
}
