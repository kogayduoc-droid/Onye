import Foundation

struct SubsonicSearchPageResult<Element> {
    let items: [Element]
    let offset: Int
    let hasMore: Bool
    let reachedLimit: Bool
}

enum SubsonicSearchPaging {
    static let maximumReceived = 10_000
    static let maximumIDBytes = 2_000

    /// Không chấp nhận trang vượt số đã yêu cầu hoặc ID sai; offset đếm các mục server trả về.
    static func append<Element>(existing: [Element], page: [Element], offset: Int, pageSize: Int,
                                id: (Element) -> String) -> SubsonicSearchPageResult<Element>? {
        guard pageSize > 0, pageSize <= maximumReceived, offset >= 0, offset <= maximumReceived,
              existing.count <= offset, page.count <= pageSize, page.count <= maximumReceived - offset else { return nil }
        let oldIDs = existing.map(id), pageIDs = page.map(id)
        func validID(_ value: String) -> Bool { !value.isEmpty && value.utf8.count <= maximumIDBytes }
        guard Set(oldIDs).count == oldIDs.count, oldIDs.allSatisfy(validID), pageIDs.allSatisfy(validID) else { return nil }
        var seen = Set(oldIDs)
        var result = existing
        for (index, item) in page.enumerated() where seen.insert(pageIDs[index]).inserted { result.append(item) }
        let next = offset + page.count
        let hasMore = next < maximumReceived && SearchPagePolicy.hasMore(received: page.count, added: result.count - existing.count, pageSize: pageSize)
        return SubsonicSearchPageResult(items: result, offset: next, hasMore: hasMore,
                                        reachedLimit: next == maximumReceived && page.count == pageSize)
    }
}

struct SubsonicSearchDisplaySnapshot: Equatable {
    let activeTerm: String
    let input: String
    let songIDs: [String]
    let artistIDs: [String]
    let albumIDs: [String]
}
