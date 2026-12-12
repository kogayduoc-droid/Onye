import XCTest
@testable import Onye

final class RemoteFavoriteClientTests: XCTestCase {
    func testSuccessResponse() {
        let data = Data(#"{"subsonic-response":{"status":"ok"}}"#.utf8)
        XCTAssertTrue(RemoteFavoriteClient.isSuccess(data))
    }
    func testRejectsFailedOrMalformedResponse() {
        XCTAssertFalse(RemoteFavoriteClient.isSuccess(Data(#"{"subsonic-response":{"status":"failed"}}"#.utf8)))
        XCTAssertFalse(RemoteFavoriteClient.isSuccess(Data("invalid".utf8)))
    }
}
