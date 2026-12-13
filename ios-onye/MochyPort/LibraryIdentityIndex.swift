import Foundation

struct LibraryIdentityResult<Element> {
    let unique: [String: Element]
    let ambiguous: Set<String>
    let invalidCount: Int
}

enum LibraryIdentityIndex {
    /// Không chọn đại khi nhiều đối tượng có cùng ID; loại mọi bản có ID mơ hồ.
    static func make<Element>(_ elements: [Element], id: (Element) -> String) -> LibraryIdentityResult<Element> {
        var unique: [String: Element] = [:]
        var ambiguous = Set<String>()
        var seen = Set<String>()
        var invalid = 0
        for element in elements {
            let key = id(element)
            guard !key.isEmpty else { invalid += 1; continue }
            if !seen.insert(key).inserted {
                unique.removeValue(forKey: key)
                ambiguous.insert(key)
            } else { unique[key] = element }
        }
        return LibraryIdentityResult(unique: unique, ambiguous: ambiguous, invalidCount: invalid)
    }

    /// Dùng cho các thao tác yêu cầu map chính xác: từ chối nếu ID rỗng hoặc trùng.
    static func exact<Element>(_ elements: [Element], id: (Element) -> String) -> [String: Element]? {
        let result = make(elements, id: id)
        guard result.invalidCount == 0, result.ambiguous.isEmpty else { return nil }
        return result.unique
    }
}

/// Một lần lập chỉ mục cho mỗi lần thay thư viện. ID trùng không phải tệp thiếu:
/// không dùng để phát, nhưng cũng không được gợi ý dọn như liên kết hỏng.
struct LocalTrackIndex {
    let unique: [String: Track]
    let ambiguous: Set<String>
    let available: Set<String>

    init(_ tracks: [Track]) {
        let result = LibraryIdentityIndex.make(tracks.filter { $0.stableID == nil }, id: { $0.id })
        unique = result.unique
        ambiguous = result.ambiguous
        available = Set(result.unique.keys)
    }

    func matches(_ track: Track) -> Bool {
        guard track.stableID == nil else { return false }
        return matches(id: track.id, url: track.url)
    }

    func matches(id: String, url: URL) -> Bool {
        guard let current = unique[id] else { return false }
        return current.url == url
    }

    func playable(_ input: [Track]) -> [Track] {
        input.filter { $0.stableID != nil || matches($0) }
    }

    func preview(_ snapshot: PlaybackSnapshot) -> PlaybackSnapshotRules.Preview? {
        PlaybackSnapshotRules.preview(snapshot, available: available)
    }
}
