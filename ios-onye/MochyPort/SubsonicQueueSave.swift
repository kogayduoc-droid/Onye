import Foundation
import CryptoKit

struct ServerQueueSaveItem: Equatable {
    let trackID: String
    let songID: String?
    let sourceKey: String?
}

struct ServerQueueSaveDraft {
    let items: [ServerQueueSaveItem]
    let currentTrackID: String
    let shuffle: Bool
    let title: String
}

enum SubsonicQueueSavePolicy {
    static let maximumItems = 100
    static let maximumURLBytes = 8_000

    static func sourceKey(server: URL, user: String, songID: String) -> String {
        let bytes = SHA256.hash(data: Data((server.absoluteString + "\n" + user + "\n" + songID).utf8))
        return "subsonic:" + bytes.map { String(format: "%02x", $0) }.joined()
    }

    static func eligible(items: [ServerQueueSaveItem], current: String?, server: URL, user: String) -> Bool {
        guard !items.isEmpty, items.count <= maximumItems, let current = current,
              Set(items.map(\.trackID)).count == items.count,
              let currentItem = items.first(where: { $0.trackID == current }), let currentSong = currentItem.songID else { return false }
        guard items.allSatisfy({ item in
            guard item.trackID.hasPrefix("subsonic:"), let id = item.songID, !id.isEmpty, id.utf8.count <= 2_000 else { return false }
            return item.sourceKey == sourceKey(server: server, user: user, songID: id)
        }) else { return false }
        // API current là song ID, không cho biết lần xuất hiện nếu bị trùng.
        return items.filter { $0.songID == currentSong }.count == 1
    }

    static func milliseconds(_ seconds: Double) -> Int64? {
        guard seconds.isFinite, (0...604_800).contains(seconds) else { return nil }
        return Int64((seconds * 1_000).rounded(.down))
    }

    static func parameters(items: [ServerQueueSaveItem], current: String, position: Double) -> [URLQueryItem]? {
        guard let milliseconds = milliseconds(position), let songID = items.first(where: { $0.trackID == current })?.songID else { return nil }
        let ids = items.compactMap(\.songID)
        guard !ids.isEmpty, ids.count == items.count else { return nil }
        return ids.map { URLQueryItem(name: "id", value: $0) } + [URLQueryItem(name: "current", value: songID), URLQueryItem(name: "position", value: String(milliseconds))]
    }
}
