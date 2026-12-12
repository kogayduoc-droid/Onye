import Foundation

struct SubsonicBookmarks: Decodable {
    let bookmark: SubsonicList<SubsonicBookmark>?
}

struct SubsonicBookmark: Decodable, Identifiable {
    let id = UUID()
    let entry: SubsonicSavedQueueEntry?
    let milliseconds: Int64?
    let changed: String?
    let comment: String?
    enum CodingKeys: String, CodingKey { case entry, position, changed, comment }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        entry = try? c.decode(SubsonicSavedQueueEntry.self, forKey: .entry)
        if let value = try? c.decode(Int64.self, forKey: .position) { milliseconds = value }
        else if let text = try? c.decode(String.self, forKey: .position) { milliseconds = Int64(text) }
        else { milliseconds = nil }
        changed = try? c.decode(String.self, forKey: .changed)
        comment = try? c.decode(String.self, forKey: .comment)
    }
    var playable: Bool {
        guard entry?.supported == true, let position = milliseconds else { return false }
        return (0...604_800_000).contains(position)
    }
    var seconds: Double { Double(milliseconds ?? 0) / 1_000 }
}

enum SubsonicBookmarkPolicy {
    static let maximumEntries = 2_000
    static func supported(_ entries: [SubsonicBookmark]) -> (entries: [SubsonicBookmark], skipped: Int, omitted: Int) {
        let supported = entries.filter(\.playable)
        return (Array(supported.prefix(maximumEntries)), entries.count - supported.count, max(0, supported.count - maximumEntries))
    }
}

struct ServerBookmarkSaveDraft {
    let trackID: String
    let songID: String
    let sourceKey: String
    let position: Int64
    let title: String
}

struct ServerBookmarkOpenDraft {
    let bookmarkID: UUID
    let previousQueue: [String]
    let previousCurrent: String?
    let previousShuffle: Bool
    let bitrate: Int
}

struct ServerBookmarkDeleteDraft {
    let bookmarkID: UUID
    let songID: String
    let milliseconds: Int64
    let changed: String
    let comment: String?
    let title: String
}

extension SubsonicBookmarkPolicy {
    static func deleteDraft(_ bookmark: SubsonicBookmark) -> ServerBookmarkDeleteDraft? {
        guard bookmark.playable, let song = bookmark.entry?.song, let position = bookmark.milliseconds,
              let changed = bookmark.changed, !changed.isEmpty, changed.utf8.count <= 2_000,
              (bookmark.comment?.utf8.count ?? 0) <= 10_000 else { return nil }
        return ServerBookmarkDeleteDraft(bookmarkID: bookmark.id, songID: song.id, milliseconds: position,
                                         changed: changed, comment: bookmark.comment, title: song.title)
    }
    static func matchesFresh(_ draft: ServerBookmarkDeleteDraft, fresh: [SubsonicBookmark]) -> Bool {
        let sameSong = fresh.filter { $0.entry?.song?.id == draft.songID }
        guard sameSong.count == 1, let current = sameSong.first, current.playable,
              current.milliseconds == draft.milliseconds, current.changed == draft.changed,
              current.comment == draft.comment else { return false }
        return true
    }
}

extension ServerBookmarkDeleteDraft: Identifiable {
    var id: UUID { bookmarkID }
}

struct ServerBookmarkEditRequest {
    let original: ServerBookmarkDeleteDraft
    let milliseconds: Int64
    let comment: String
}

enum ServerBookmarkEditOutcome {
    case updated, stale, checkFailed, requestTooLong, uncertain
}

enum ServerBookmarkEditPolicy {
    static func milliseconds(from input: String) -> Int64? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        let components = text.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...2).contains(components.count), !components[0].isEmpty, components[0].count <= 6,
              components[0].utf8.allSatisfy({ (48...57).contains($0) }), let whole = Int64(components[0]) else { return nil }
        var fraction: Int64 = 0
        if components.count == 2 {
            let digits = components[1]
            guard !digits.isEmpty, digits.count <= 3, digits.utf8.allSatisfy({ (48...57).contains($0) }),
                  let raw = Int64(digits) else { return nil }
            fraction = raw * (digits.count == 1 ? 100 : digits.count == 2 ? 10 : 1)
        }
        let value = whole * 1_000 + fraction
        return (0...604_800_000).contains(value) ? value : nil
    }
    static func validComment(_ text: String) -> Bool {
        text.count <= 300 && text.utf8.count <= 1_000 &&
        !text.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
    }
    static func displaySeconds(_ milliseconds: Int64) -> String {
        String(milliseconds / 1_000) + "." + String(format: "%03d", Int(milliseconds % 1_000))
    }
}
