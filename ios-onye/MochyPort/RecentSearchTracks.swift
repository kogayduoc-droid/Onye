import Foundation

/// Chỉ ID tệp cục bộ được mở từ kết quả tìm, không lưu câu tìm hay URL.
enum RecentSearchTracks {
    static let maximum = 30

    static func record(_ id: String, query: String, isLocal: Bool, available: Set<String>, in existing: [String]) -> [String]? {
        guard isLocal, !LibrarySearch.normalized(query).isEmpty,
              !id.isEmpty, id.utf8.count <= PlaylistPolicy.maximumTrackIDBytes,
              available.contains(id), valid(existing) else { return nil }
        return Array(([id] + existing.filter { $0 != id }).prefix(maximum))
    }

    static func valid(_ ids: [String]) -> Bool {
        ids.count <= maximum && Set(ids).count == ids.count && ids.allSatisfy { !$0.isEmpty && $0.utf8.count <= PlaylistPolicy.maximumTrackIDBytes }
    }

    static func clearing(expected: [String], current: [String]) -> [String]? {
        guard valid(expected), valid(current), expected == current else { return nil }
        return []
    }
}
