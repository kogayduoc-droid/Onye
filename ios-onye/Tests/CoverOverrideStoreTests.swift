import Foundation
import XCTest
@testable import Onye

final class CoverOverrideStoreTests: XCTestCase {
    func testFilenameIsStableAndContainsNoSourceName() {
        let one = CoverOverrideStore.filename(for: "private song.mp3")
        XCTAssertEqual(one, CoverOverrideStore.filename(for: "private song.mp3"))
        XCTAssertNotEqual(one, CoverOverrideStore.filename(for: "other.mp3"))
        XCTAssertFalse(one.contains("private"))
        XCTAssertEqual(one.count, 68)
        XCTAssertTrue(one.hasSuffix(".jpg"))
    }
    func testInvalidImageCannotBecomeThumbnail() {
        XCTAssertNil(LocalLibrary.thumbnailJPEG(Data([1, 2, 3])))
    }
    func testBoundedImageRead() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("test.jpg")
        try Data([1, 2, 3]).write(to: file)
        XCTAssertEqual(try CoverOverrideStore.readImage(file), Data([1, 2, 3]))
        try Data(repeating: 0, count: CoverOverrideStore.maximumInputBytes + 1).write(to: file)
        XCTAssertThrowsError(try CoverOverrideStore.readImage(file)) { error in
            guard let failure = error as? BoundedFileReader.Failure, case .tooLarge = failure else { return XCTFail("Expected tooLarge, got \(error)") }
        }
    }
    func testExportDocumentKeepsBytes() throws {
        let bytes = Data([0xff, 0xd8, 0xff, 0xd9])
        let document = CoverExportDocument(data: bytes)
        XCTAssertEqual(document.data, bytes)
    }
}
