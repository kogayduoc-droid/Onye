import XCTest
@testable import Onye

final class DownloadFormatPolicyTests: XCTestCase {
    func testKnownMIMEPreferredOverExtension() {
        XCTAssertEqual(DownloadFormatPolicy.fileExtension(mime: "Audio/MPEG", originalExtension: "flac", allowFallback: true), "mp3")
        XCTAssertEqual(DownloadFormatPolicy.fileExtension(mime: "audio/flac", originalExtension: nil, allowFallback: false), "flac")
    }
    func testOnlyGenericBinaryAllowsSafeExtensionFallback() {
        XCTAssertEqual(DownloadFormatPolicy.fileExtension(mime: "application/octet-stream", originalExtension: "FLAC", allowFallback: true), "flac")
        XCTAssertNil(DownloadFormatPolicy.fileExtension(mime: "application/octet-stream", originalExtension: "flac", allowFallback: false))
        XCTAssertNil(DownloadFormatPolicy.fileExtension(mime: "text/html", originalExtension: "mp3", allowFallback: true))
        XCTAssertNil(DownloadFormatPolicy.fileExtension(mime: nil, originalExtension: "../mp3", allowFallback: true))
    }
}
