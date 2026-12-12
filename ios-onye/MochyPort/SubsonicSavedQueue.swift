import Foundation

struct SubsonicSavedQueue: Decodable {
    let current: String?
    let position: Int64?
    let entry: SubsonicList<SubsonicSavedQueueEntry>?
    enum CodingKeys: String, CodingKey { case current, position, entry }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let value = try? c.decode(String.self, forKey: .current) { current = value }
        else if let value = try? c.decode(Int64.self, forKey: .current) { current = String(value) }
        else { current = nil }
        if let value = try? c.decode(Int64.self, forKey: .position) { position = value }
        else if let value = try? c.decode(String.self, forKey: .position) { position = Int64(value) }
        else { position = c.contains(.position) ? nil : 0 }
        entry = try c.decodeIfPresent(SubsonicList<SubsonicSavedQueueEntry>.self, forKey: .entry)
    }
}

struct SubsonicSavedQueueEntry: Decodable {
    let song: SubsonicSong?
    let isVideo: Bool
    let isDirectory: Bool
    let type: String?
    let mediaType: String?
    enum CodingKeys: String, CodingKey { case isVideo, isDir, type, mediaType }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        song = try? SubsonicSong(from: decoder)
        func flag(_ key: CodingKeys) -> Bool {
            guard c.contains(key) else { return false }
            if let value = try? c.decode(Bool.self, forKey: key) { return value }
            if let value = try? c.decode(String.self, forKey: key) { return !["false", "0"].contains(value.lowercased()) }
            if let value = try? c.decode(Int.self, forKey: key) { return value != 0 }
            return true
        }
        isVideo = flag(.isVideo)
        isDirectory = flag(.isDir)
        type = try? c.decode(String.self, forKey: .type)
        mediaType = try? c.decode(String.self, forKey: .mediaType)
    }
    var supported: Bool {
        guard !isVideo, !isDirectory, let song = song, !song.id.isEmpty, song.id.utf8.count <= 2_000,
              !song.title.isEmpty, song.title.utf8.count <= 4_000 else { return false }
        if let type = type, type.lowercased() != "music" { return false }
        if let mediaType = mediaType, mediaType.lowercased() != "song" { return false }
        return true
    }
}

struct SavedQueuePlan {
    let songs: [SubsonicSong]
    let unsupported: Int
    let omitted: Int
    let currentTitle: String?
    let currentID: String?
    let currentMatches: Int
    let positionSeconds: Int64?
}

enum SubsonicSavedQueuePolicy {
    static let maximumEntries = 10_000
    static func plan(_ queue: SubsonicSavedQueue) -> SavedQueuePlan {
        let entries = queue.entry?.items ?? []
        let allowed = entries.filter(\.supported).compactMap(\.song)
        let songs = Array(allowed.prefix(maximumEntries))
        let matching = queue.current.map { current in songs.filter { $0.id == current } } ?? []
        let pos = queue.position.flatMap { (0...604_800_000).contains($0) ? $0 / 1_000 : nil }
        return SavedQueuePlan(songs: songs, unsupported: entries.count - allowed.count,
                              omitted: max(0, allowed.count - songs.count), currentTitle: matching.first?.title,
                              currentID: matching.count == 1 ? matching.first?.id : nil, currentMatches: matching.count, positionSeconds: pos)
    }
}

struct ServerQueueResumeCandidate {
    let token: UUID
    let currentIndex: Int
    let position: Int64
    let songIDs: [String]
    let title: String
}

struct ServerQueueResumeDraft {
    let candidate: ServerQueueResumeCandidate
    let previousQueue: [String]
    let previousCurrent: String?
    let previousShuffle: Bool
    let bitrate: Int
}

enum ServerQueueResumePolicy {
    static func candidate(_ plan: SavedQueuePlan) -> ServerQueueResumeCandidate? {
        guard let id = plan.currentID, let seconds = plan.positionSeconds,
              let index = plan.songs.firstIndex(where: { $0.id == id }),
              plan.songs.filter({ $0.id == id }).count == 1 else { return nil }
        return ServerQueueResumeCandidate(token: UUID(), currentIndex: index, position: seconds,
                                          songIDs: plan.songs.map(\.id), title: plan.songs[index].title)
    }
    static func valid(_ draft: ServerQueueResumeDraft, candidate: ServerQueueResumeCandidate?, songIDs: [String],
                      queue: [String], current: String?, shuffle: Bool, bitrate: Int) -> Bool {
        guard let candidate = candidate, draft.candidate.token == candidate.token,
              candidate.songIDs == songIDs, candidate.songIDs == draft.candidate.songIDs,
              candidate.currentIndex == draft.candidate.currentIndex, candidate.position == draft.candidate.position,
              queue == draft.previousQueue, current == draft.previousCurrent, shuffle == draft.previousShuffle,
              bitrate == draft.bitrate, songIDs.indices.contains(candidate.currentIndex),
              (0...604_800).contains(candidate.position) else { return false }
        return true
    }
}
