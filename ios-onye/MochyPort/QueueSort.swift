import Foundation

enum QueueSortOrder: String, CaseIterable, Identifiable {
    case title, artist, album
    var id: String { rawValue }
    var label: String {
        switch self { case .title: return "Tên bài"; case .artist: return "Nghệ sĩ"; case .album: return "Album" }
    }
    var libraryOrder: LibrarySort {
        switch self { case .title: return .title; case .artist: return .artist; case .album: return .album }
    }
}

struct QueueSortPlan {
    let original: [String]
    let sorted: [String]
    let current: String
    let affected: Int
}

enum QueueSortPolicy {
    static func plan(keys: [LibrarySortKey], current: String, order: QueueSortOrder) -> QueueSortPlan? {
        let ids = keys.map(\.id)
        guard !current.isEmpty, ids.count <= QueueRules.maximumQueue, ids.allSatisfy({ !$0.isEmpty }),
              let index = ids.firstIndex(of: current), Set(ids).count == ids.count else { return nil }
        let prefix = Array(ids.prefix(index + 1))
        let remaining = keys.dropFirst(index + 1).sorted { LibrarySortRules.less($0, $1, by: order.libraryOrder) }.map(\.id)
        return QueueSortPlan(original: ids, sorted: prefix + remaining, current: current, affected: remaining.count)
    }

    static func mayApply(expected: [String], proposed: [String], current: String, actual: [String], actualCurrent: String?, shuffle: Bool) -> Bool {
        guard !shuffle, current == actualCurrent, actual == expected, expected.count <= QueueRules.maximumQueue,
              expected.allSatisfy({ !$0.isEmpty }), expected.count == proposed.count,
              Set(expected).count == expected.count, Set(expected) == Set(proposed),
              let index = expected.firstIndex(of: current), proposed.firstIndex(of: current) == index else { return false }
        return expected.prefix(index + 1).elementsEqual(proposed.prefix(index + 1))
    }
}
