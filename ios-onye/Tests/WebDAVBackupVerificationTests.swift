import XCTest
@testable import Onye

final class WebDAVBackupVerificationTests: XCTestCase {
    func testDigestDetectsChangedData() {
        let original = Data("abc".utf8)
        let hash = WebDAVBackupVerification.sha256(original)
        XCTAssertEqual(hash, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertTrue(WebDAVBackupVerification.matches(original, expected: hash))
        XCTAssertFalse(WebDAVBackupVerification.matches(Data("abd".utf8), expected: hash))
        XCTAssertFalse(WebDAVBackupVerification.matches(original, expected: "bad"))
    }
}
