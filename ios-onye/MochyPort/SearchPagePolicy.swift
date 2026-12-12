import Foundation

enum SearchPagePolicy {
    static func queryMatches(_ current: String, previous: String) -> Bool {
        current.trimmingCharacters(in: .whitespacesAndNewlines) == previous
    }
    static func hasMore(received: Int, added: Int, pageSize: Int) -> Bool {
        pageSize > 0 && received == pageSize && added > 0
    }
}
