import Foundation

/// Lưu tùy chọn độc lập với bài hát, không lưu truy vấn, URL hay bài nhạc.
enum RecentSearchGroupStorage {
    static let key = "onye.recentSearch.groups"
    static let maximumBytes = 200_000
    enum State: Equatable { case session, saved([RecentSearchGroup]), invalid }

    private struct Record: Codable {
        let kind: String
        let name: String?
        let artist: String?
        let playlistID: UUID?

        init(_ group: RecentSearchGroup) {
            switch group {
            case .artist(.unknown): kind = "artist"; name = nil; artist = nil; playlistID = nil
            case .artist(.known(let value)): kind = "artist"; name = value; artist = nil; playlistID = nil
            case .album(let key): kind = "album"; name = key.name; artist = key.artist; playlistID = nil
            case .playlist(let id): kind = "playlist"; name = nil; artist = nil; playlistID = id
            }
        }
        var group: RecentSearchGroup? {
            switch kind {
            case "artist":
                guard artist == nil, playlistID == nil else { return nil }
                return .artist(name.map(LocalArtistKey.known) ?? .unknown)
            case "album":
                guard playlistID == nil else { return nil }
                return .album(AlbumGroupKey(name: name, artist: artist))
            case "playlist":
                guard name == nil, artist == nil, let id = playlistID else { return nil }
                return .playlist(id)
            default: return nil
            }
        }
    }
    private struct Envelope: Codable { let version: Int; let entries: [Record] }

    static func encode(_ groups: [RecentSearchGroup]) -> Data? {
        guard RecentSearchGroups.valid(groups),
              let data = try? JSONEncoder().encode(Envelope(version: 1, entries: groups.map { Record($0) })),
              data.count <= maximumBytes else { return nil }
        return data
    }
    static func decode(_ data: Data) -> [RecentSearchGroup]? {
        guard data.count <= maximumBytes, let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              envelope.version == 1, envelope.entries.count <= RecentSearchGroups.maximum else { return nil }
        let groups = envelope.entries.compactMap(\.group)
        guard groups.count == envelope.entries.count, RecentSearchGroups.valid(groups) else { return nil }
        return groups
    }
    static func read(_ defaults: UserDefaults) -> State {
        guard let raw = defaults.object(forKey: key) else { return .session }
        guard let data = raw as? Data, let groups = decode(data) else { return .invalid }
        return .saved(groups)
    }
    static func write(_ groups: [RecentSearchGroup], expected: State, defaults: UserDefaults) -> Bool {
        guard let data = encode(groups), read(defaults) == expected else { return false }
        defaults.set(data, forKey: key)
        return true
    }
    static func disable(expected: [RecentSearchGroup], defaults: UserDefaults) -> Bool {
        guard read(defaults) == .saved(expected) else { return false }
        defaults.removeObject(forKey: key)
        return true
    }
    static func storedSnapshot(_ defaults: UserDefaults) -> Data? {
        guard let raw = defaults.object(forKey: key),
              let data = try? PropertyListSerialization.data(fromPropertyList: ["value": raw], format: .binary, options: 0),
              data.count <= maximumBytes + 10_000 else { return nil }
        return data
    }
    static func discardStored(_ snapshot: Data, defaults: UserDefaults) -> Bool {
        guard storedSnapshot(defaults) == snapshot else { return false }
        defaults.removeObject(forKey: key)
        return true
    }
}
