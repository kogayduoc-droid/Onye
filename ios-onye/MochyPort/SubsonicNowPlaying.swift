import Foundation

struct SubsonicNowPlayingCollection: Decodable {
    let entry: SubsonicList<SubsonicNowPlayingEntry>?
}

struct SubsonicNowPlayingEntry: Decodable {
    let title: String?
    let artist: String?
    let username: String?
    let playerName: String?
    let minutesAgo: Int?
    let state: String?

    enum CodingKeys: String, CodingKey { case title, artist, username, playerName, minutesAgo, state }
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = try? container.decode(String.self, forKey: .title)
        artist = try? container.decode(String.self, forKey: .artist)
        username = try? container.decode(String.self, forKey: .username)
        playerName = try? container.decode(String.self, forKey: .playerName)
        if let number = try? container.decode(Int.self, forKey: .minutesAgo) { minutesAgo = number }
        else if let string = try? container.decode(String.self, forKey: .minutesAgo) { minutesAgo = Int(string) }
        else { minutesAgo = nil }
        state = try? container.decode(String.self, forKey: .state)
    }
    private static func clean(_ value: String?, fallback: String) -> String {
        guard let value = value else { return fallback }
        let safe = String(String.UnicodeScalarView(value.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }).prefix(200))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return safe.isEmpty ? fallback : safe
    }
    var displayTitle: String { Self.clean(title, fallback: "Không rõ tên bài") }
    var displayArtist: String { Self.clean(artist, fallback: "Nghệ sĩ không rõ") }
    var displayUser: String { Self.clean(username, fallback: "Không rõ tài khoản") }
    var displayPlayer: String { Self.clean(playerName, fallback: "Không rõ thiết bị") }
    var displayAge: String {
        guard let minutes = minutesAgo, (0...525_600).contains(minutes) else { return "Không rõ thời điểm cập nhật" }
        return minutes == 0 ? "Cập nhật dưới 1 phút trước" : "Cập nhật khoảng \(minutes) phút trước"
    }
    var displayState: String {
        switch state?.lowercased() {
        case "starting": return "Đang bắt đầu"
        case "playing": return "Đang phát"
        case "paused": return "Tạm dừng"
        case "stopped": return "Đã dừng"
        default: return "Không rõ trạng thái"
        }
    }
}

enum SubsonicNowPlayingPolicy {
    static let maximumEntries = 2_000
    static func limit(_ entries: [SubsonicNowPlayingEntry]) -> (entries: [SubsonicNowPlayingEntry], truncated: Bool) {
        (Array(entries.prefix(maximumEntries)), entries.count > maximumEntries)
    }
}
