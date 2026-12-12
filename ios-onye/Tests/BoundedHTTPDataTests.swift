import XCTest
@testable import Onye

final class BoundedHTTPDataTests: XCTestCase {
    func testRejectsInsecureSchemeAndInvalidLimitsBeforeNetwork() async {
        do {
            _ = try await BoundedHTTPData.get(URL(string: "http://example.invalid")!, maximum: 100)
            XCTFail("Expected rejection")
        } catch BoundedHTTPData.Failure.invalidURL {} catch { XCTFail("Unexpected error: \(error)") }
        do {
            _ = try await BoundedHTTPData.get(URL(string: "https://example.invalid")!, maximum: 0)
            XCTFail("Expected rejection")
        } catch BoundedHTTPData.Failure.invalidURL {} catch { XCTFail("Unexpected error: \(error)") }
    }
}
