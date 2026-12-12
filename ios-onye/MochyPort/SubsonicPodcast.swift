import Foundation

struct SubsonicPodcastCollection: Decodable {
    let channel: SubsonicList<SubsonicPodcastChannel>?
}
struct SubsonicPodcastChannel: Decodable, Identifiable {
    let id: String
    let title: String?
    let status: String?
    let episode: SubsonicList<SubsonicPodcastEpisode>?
    var valid: Bool { !id.isEmpty && id.utf8.count <= 2_000 && (title?.utf8.count ?? 0) <= 4_000 }
    var displayName: String { title.flatMap { $0.isEmpty ? nil : String($0.prefix(300)) } ?? "Podcast không tên" }
}
struct SubsonicPodcastEpisode: Decodable, Identifiable {
    let id: String
    let streamId: String?
    let channelId: String?
    let title: String?
    let status: String?
    let publishDate: String?
    let isVideo: Bool
    enum CodingKeys: String, CodingKey { case id, streamId, channelId, title, status, publishDate, isVideo }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        streamId = try? c.decode(String.self, forKey: .streamId)
        channelId = try? c.decode(String.self, forKey: .channelId)
        title = try? c.decode(String.self, forKey: .title)
        status = try? c.decode(String.self, forKey: .status)
        publishDate = try? c.decode(String.self, forKey: .publishDate)
        if let value = try? c.decode(Bool.self, forKey: .isVideo) { isVideo = value }
        else if let value = try? c.decode(String.self, forKey: .isVideo) { isVideo = value.lowercased() != "false" }
        else { isVideo = false }
    }
    func playable(channel: String) -> Bool {
        guard !id.isEmpty, id.utf8.count <= 2_000, let stream = streamId, !stream.isEmpty, stream.utf8.count <= 2_000,
              status?.lowercased() == "completed", !isVideo, channelId == nil || channelId == channel,
              (title?.utf8.count ?? 0) <= 4_000 else { return false }
        return true
    }
    var displayName: String { title.flatMap { $0.isEmpty ? nil : String($0.prefix(300)) } ?? "Tập không tên" }
}

enum SubsonicPodcastPolicy {
    static func playable(_ episodes: [SubsonicPodcastEpisode], channel: String) -> [SubsonicPodcastEpisode] {
        var seen = Set<String>()
        return episodes.filter { $0.playable(channel: channel) && seen.insert($0.id).inserted }
    }
}
