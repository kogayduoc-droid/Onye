import XCTest
@testable import Onye

final class SearchPagePolicyTests: XCTestCase {
    func testChangedQueryRejected() {
        XCTAssertTrue(SearchPagePolicy.queryMatches(" jazz ", previous: "jazz"))
        XCTAssertFalse(SearchPagePolicy.queryMatches("rock", previous: "jazz"))
    }
    func testPaginationStopsOnShortOrRepeatedPage() {
        XCTAssertTrue(SearchPagePolicy.hasMore(received: 50, added: 48, pageSize: 50))
        XCTAssertFalse(SearchPagePolicy.hasMore(received: 49, added: 49, pageSize: 50))
        XCTAssertFalse(SearchPagePolicy.hasMore(received: 50, added: 0, pageSize: 50))
    }
}
