import Foundation

/// Tùy chọn chỉ lưu tên tệp cục bộ, không lưu truy vấn hay URL.
enum RecentSearchStorage {
    static let key = "onye.recentSearch.trackIDs"
    enum State: Equatable {
        case session, saved([String]), invalid
    }

    static func read(_ defaults: UserDefaults) -> State {
        guard let raw = defaults.object(forKey: key) else { return .session }
        guard let ids = raw as? [String], RecentSearchTracks.valid(ids) else { return .invalid }
        return .saved(ids)
    }

    static func write(_ ids: [String], expected: State, defaults: UserDefaults) -> Bool {
        guard RecentSearchTracks.valid(ids), read(defaults) == expected else { return false }
        defaults.set(ids, forKey: key)
        return true
    }

    static func disable(expected: [String], defaults: UserDefaults) -> Bool {
        guard read(defaults) == .saved(expected) else { return false }
        defaults.removeObject(forKey: key)
        return true
    }

    /// Snapshot thô để yêu cầu xác nhận trước khi dọn dữ liệu sai định dạng.
    static func storedSnapshot(_ defaults: UserDefaults) -> Data? {
        guard let raw = defaults.object(forKey: key),
              let data = try? PropertyListSerialization.data(fromPropertyList: ["value": raw], format: .binary, options: 0),
              data.count <= 100_000 else { return nil }
        return data
    }

    static func discardStored(_ snapshot: Data, defaults: UserDefaults) -> Bool {
        guard storedSnapshot(defaults) == snapshot else { return false }
        defaults.removeObject(forKey: key)
        return true
    }
}
