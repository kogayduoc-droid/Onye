import XCTest
@testable import Onye

final class LibraryIdentityIndexTests: XCTestCase {
    private struct Item { let id: String; let value: Int }

    func testUniqueIndexDropsAllAmbiguousCopiesAndEmptyIDs() {
        let items = [Item(id: "ok", value: 1), Item(id: "duplicate", value: 2), Item(id: "duplicate", value: 3),
                     Item(id: "duplicate", value: 4), Item(id: "", value: 5)]
        let result = LibraryIdentityIndex.make(items, id: { $0.id })
        XCTAssertEqual(result.unique["ok"]?.value, 1)
        XCTAssertNil(result.unique["duplicate"])
        XCTAssertEqual(result.ambiguous, ["duplicate"])
        XCTAssertEqual(result.invalidCount, 1)
        XCTAssertNil(LibraryIdentityIndex.exact(items, id: { $0.id }))
    }
    func testExactReturnsAllValidItemsOrRefusesDuplicates() throws {
        let items = [Item(id: "a", value: 1), Item(id: "b", value: 2)]
        let index = try XCTUnwrap(LibraryIdentityIndex.exact(items, id: { $0.id }))
        XCTAssertEqual(index["a"]?.value, 1)
        XCTAssertEqual(index["b"]?.value, 2)
        XCTAssertNil(LibraryIdentityIndex.exact(items + [Item(id: "a", value: 3)], id: { $0.id }))
    }
    func testEmptyAndRepeatedRecentIDsDoNotDuplicateRows() {
        let result = LibraryIdentityIndex.make([Item(id: "a", value: 10)], id: { $0.id })
        let recent = LibraryRules.unique(["missing", "a", "a", ""], key: { $0 }).compactMap { result.unique[$0] }
        XCTAssertEqual(recent.map(\.value), [10])
        XCTAssertTrue(LibraryIdentityIndex.make([Item](), id: { $0.id }).unique.isEmpty)
        XCTAssertNotNil(LibraryIdentityIndex.exact([Item](), id: { $0.id }))
    }
    func testIdentifierComparisonDistinguishesLetterCase() {
        let items = [Item(id: "A.mp3", value: 1), Item(id: "a.mp3", value: 2)]
        let result = LibraryIdentityIndex.make(items, id: { $0.id })
        XCTAssertTrue(result.ambiguous.isEmpty)
        XCTAssertEqual(result.unique.count, 2)
    }
}
