import Foundation

struct SubsonicPlaylistBatchPlan {
    let ids: [String]
    let invalid: Int
    let overLimit: Int
}

enum SubsonicPlaylistBatch {
    static let maximumSongs = 50
    static let maximumIDBytes = 128
    static let maximumURLBytes = 7_000

    /// Giữ cả các lần xuất hiện lặp lại; server có thể cho phép bài lặp trong playlist.
    static func plan(_ ids: [String]) -> SubsonicPlaylistBatchPlan {
        var valid: [String] = []
        var invalid = 0, overLimit = 0
        for id in ids {
            guard !id.isEmpty, id.utf8.count <= maximumIDBytes else { invalid += 1; continue }
            guard valid.count < maximumSongs else { overLimit += 1; continue }
            valid.append(id)
        }
        return SubsonicPlaylistBatchPlan(ids: valid, invalid: invalid, overLimit: overLimit)
    }

    static func parameters(playlistID: String, ids: [String]) -> [URLQueryItem]? {
        guard !playlistID.isEmpty, playlistID.utf8.count <= maximumIDBytes,
              !ids.isEmpty, ids.count <= maximumSongs,
              ids.allSatisfy({ !$0.isEmpty && $0.utf8.count <= maximumIDBytes }) else { return nil }
        return [URLQueryItem(name: "playlistId", value: playlistID)] + ids.map { URLQueryItem(name: "songIdToAdd", value: $0) }
    }
}
