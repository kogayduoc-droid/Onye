import Foundation

struct SubsonicRecentKey: Hashable {
    enum Kind: String { case song, album, artist, playlist }
    let kind: Kind
    let itemID: String
}

struct SubsonicRecentItem: Identifiable, Equatable {
    let id: SubsonicRecentKey
    let title: String
    let byline: String?
    var kindLabel: String {
        switch id.kind { case .song: return "Bài hát"; case .album: return "Album"; case .artist: return "Nghệ sĩ"; case .playlist: return "Playlist" }
    }
}

enum SubsonicRecentSearch {
    static let maximum = 30
    static func item(kind: SubsonicRecentKey.Kind, id: String, title: String, byline: String?) -> SubsonicRecentItem? {
        guard !id.isEmpty, id.utf8.count <= 2_000,
              !id.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else { return nil }
        func clean(_ input: String?) -> String? {
            guard let input = input else { return nil }
            let scalars = input.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
            let text = String(String.UnicodeScalarView(scalars)).trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : String(text.prefix(200))
        }
        guard let title = clean(title) else { return nil }
        return SubsonicRecentItem(id: SubsonicRecentKey(kind: kind, itemID: id), title: title, byline: clean(byline))
    }
    static func valid(_ items: [SubsonicRecentItem]) -> Bool {
        items.count <= maximum && Set(items.map(\.id)).count == items.count && items.allSatisfy { item in
            self.item(kind: item.id.kind, id: item.id.itemID, title: item.title, byline: item.byline) == item
        }
    }
    static func record(_ item: SubsonicRecentItem, existing: [SubsonicRecentItem]) -> [SubsonicRecentItem]? {
        guard valid(existing), valid([item]) else { return nil }
        return Array(([item] + existing.filter { $0.id != item.id }).prefix(maximum))
    }
    static func matchesResponseID(requested: String, returned: String?) -> Bool {
        guard !requested.isEmpty, requested.utf8.count <= 2_000 else { return false }
        return returned == nil || returned == requested
    }

    static func playlistIndex(requested: String, playlistIDs: [String], returned: String?, entryCount: Int) -> Int? {
        guard playlistIDs.count <= 10_000, entryCount >= 0, entryCount <= 10_000,
              matchesResponseID(requested: requested, returned: returned) else { return nil }
        let matches = playlistIDs.indices.filter { playlistIDs[$0] == requested }
        return matches.count == 1 ? matches.first : nil
    }
    static func clearing(expected: [SubsonicRecentItem], current: [SubsonicRecentItem]) -> [SubsonicRecentItem]? {
        guard valid(expected), expected == current else { return nil }
        return []
    }
}
