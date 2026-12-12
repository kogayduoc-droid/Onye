import Foundation
import CryptoKit

enum PodcastProgress {
    static let maximumEntries = 5_000
    static let prefix = "subsonic:podcast:"
    static func identifier(server: URL, user: String, channel: String, episode: String) -> String {
        let raw = server.absoluteString + "\n" + user + "\npodcast\n" + channel + "\n" + episode
        let hash = SHA256.hash(data: Data(raw.utf8)).map { String(format: "%02x", $0) }.joined()
        return prefix + hash
    }
    static func validID(_ id: String) -> Bool {
        guard id.hasPrefix(prefix) else { return false }
        let hash = id.dropFirst(prefix.count)
        return hash.utf8.count == 64 && hash.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
    static func valid(_ values: [String: Double]) -> Bool {
        values.count <= maximumEntries && values.allSatisfy { validID($0.key) && LocalBookmarks.isPositionValid($0.value) }
    }
    static func setting(id: String, position: Double, in existing: [String: Double]) -> [String: Double]? {
        guard validID(id), LocalBookmarks.isPositionValid(position), position > 0,
              existing[id] != nil || existing.count < maximumEntries else { return nil }
        var result = existing
        result[id] = position
        return result
    }
}
