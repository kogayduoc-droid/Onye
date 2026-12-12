import Foundation
import XCTest
@testable import Onye

final class BoundedFileReaderTests: XCTestCase {
    func testEmptyAndExactLimitAndOverLimit() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try Data().write(to: url)
        XCTAssertEqual(try BoundedFileReader.read(url, maximum: 0), Data())
        let contents = Data(repeating: 42, count: 65_537)
        try contents.write(to: url)
        XCTAssertEqual(try BoundedFileReader.read(url, maximum: contents.count), contents)
        XCTAssertThrowsError(try BoundedFileReader.read(url, maximum: contents.count - 1)) { error in
            guard let failure = error as? BoundedFileReader.Failure, case .tooLarge = failure else { return XCTFail("Expected tooLarge") }
        }
    }

    func testInvalidLimitAndMissingFile() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        XCTAssertThrowsError(try BoundedFileReader.read(missing, maximum: -1))
        XCTAssertThrowsError(try BoundedFileReader.read(missing, maximum: Int.max))
        XCTAssertThrowsError(try BoundedFileReader.read(missing, maximum: 10))
    }
}
