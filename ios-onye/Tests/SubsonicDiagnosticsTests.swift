import Foundation
import XCTest
@testable import Onye

final class SubsonicDiagnosticsTests: XCTestCase {
    func testDecodeAndNormalizeExtensions() throws {
        let json = #"{"subsonic-response":{"status":"ok","version":"1.16.1","openSubsonic":true,"openSubsonicExtensions":[{"name":"songLyrics","versions":[2,1,2]},{"name":"songLyrics","versions":[3]}]}}"#
        let response = try JSONDecoder().decode(SubsonicDiagnosticEnvelope.self, from: Data(json.utf8)).response
        XCTAssertEqual(SubsonicDiagnostics.apiVersion(response.version), "1.16.1")
        XCTAssertEqual(SubsonicDiagnostics.extensions(response.openSubsonicExtensions)?["songLyrics"], [1, 2, 3])
        XCTAssertNil(SubsonicDiagnostics.extensions(nil))
        XCTAssertEqual(SubsonicDiagnostics.extensions([])?.count, 0)
    }
    func testRejectUntrustedDisplayValuesAndNeverShowServerErrorText() throws {
        XCTAssertNil(SubsonicDiagnostics.apiVersion("https://host/?token=secret"))
        let json = #"{"subsonic-response":{"status":"failed","error":{"code":40,"message":"secret token"}}}"#
        let response = try JSONDecoder().decode(SubsonicDiagnosticEnvelope.self, from: Data(json.utf8)).response
        let message = SubsonicDiagnostics.safeError(response.error?.code)
        XCTAssertFalse(message.contains("secret"))
        XCTAssertTrue(message.contains("xác thực"))
        let bad = SubsonicDiagnosticEnvelope.Extension(name: "secret?token=x", versions: [1])
        XCTAssertNil(SubsonicDiagnostics.extensions([bad]))
        let badVersion = SubsonicDiagnosticEnvelope.Extension(name: "songLyrics", versions: [0])
        XCTAssertNil(SubsonicDiagnostics.extensions([badVersion]))
    }
}
