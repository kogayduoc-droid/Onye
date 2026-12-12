import XCTest
@testable import Onye

final class LocalBookmarkEditingTests: XCTestCase {
    func testCompareAndSetPreservesOtherMarks() throws {
        let updated = try XCTUnwrap(LocalBookmarkEditing.proposed(id: "a", original: 10, newPosition: 25.5, current: ["a": 10, "b": 2]))
        XCTAssertEqual(updated["a"], 25.5)
        XCTAssertEqual(updated["b"], 2)
        XCTAssertNil(LocalBookmarkEditing.proposed(id: "a", original: 10, newPosition: 4, current: ["a": 11]))
        XCTAssertNil(LocalBookmarkEditing.proposed(id: "a", original: 10, newPosition: .infinity, current: ["a": 10]))
    }
    func testUndoRejectsInvalidationAndConflicts() throws {
        var undo = LocalBookmarkEditUndo(id: "a", original: 10, expected: 15)
        XCTAssertEqual(LocalBookmarkEditing.restored(undo, current: ["a": 15, "other": 1])?["a"], 10)
        XCTAssertNil(LocalBookmarkEditing.restored(undo, current: ["a": 12]))
        undo.invalidated = true
        XCTAssertNil(LocalBookmarkEditing.restored(undo, current: ["a": 15]))
    }
    func testCSVIncludesMissingAndEscapesFormula() throws {
        let data = try XCTUnwrap(LocalBookmarkReport.csv(bookmarks: ["=name,\"x\"": 10.25, "b": 4], available: ["b"], date: Date(timeIntervalSince1970: 0)))
        XCTAssertEqual(Array(data.prefix(3)), [0xef, 0xbb, 0xbf])
        let csv = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(csv.contains("\"'=name,\"\"x\"\"\""))
        XCTAssertTrue(csv.contains("\"10.25\",\"no\""))
        XCTAssertNil(LocalBookmarkReport.csv(bookmarks: ["x": .nan], available: []))
    }
}
