import Foundation
import CoreFoundation

/// Phát hiện dữ liệu đã lưu bị lỗi trước khi tạo backup/undo từ trạng thái fallback rỗng.
enum BackupStorageAudit {
    private static let maximumStoredBytes = 10_000_000

    struct Issue: Equatable {
        let key: String
        let label: String
    }
    static func problems(defaults: UserDefaults) -> [String] {
        var seen = Set<String>()
        return issues(defaults: defaults).map(\.label).filter { seen.insert($0).inserted }
    }
    static func issues(defaults: UserDefaults) -> [Issue] {
        var bad: [Issue] = []
        func check<T: Decodable>(_ key: String, label: String, type: T.Type, maximum: Int = maximumStoredBytes, valid: (T) -> Bool) {
            guard let raw = defaults.object(forKey: key) else { return }
            guard let data = raw as? Data, data.count <= maximum,
                  let value = try? JSONDecoder().decode(T.self, from: data), valid(value) else {
                bad.append(Issue(key: key, label: label)); return
            }
        }
        func backup(playlists: [LocalPlaylist] = [], favorites: [String] = [], recent: [String] = [], offline: [String: OfflineTrackInfo] = [:]) -> LibraryBackup {
            LibraryBackup(version: 1, playlists: playlists, favorites: favorites, recentIDs: recent, offlineInfo: offline, lyrics: [:], lyricOffsets: [:])
        }
        check("onye.playlists", label: "Playlist", type: [LocalPlaylist].self) { backup(playlists: $0).isValid() }
        check("onye.offline.info", label: "Thông tin bài tải", type: [String: OfflineTrackInfo].self) { backup(offline: $0).isValid() }
        check("onye.track.overrides", label: "Thông tin tùy chỉnh", type: [String: TrackOverride].self) {
            $0.count <= 50_000 && $0.allSatisfy { !$0.key.isEmpty && $0.key.utf8.count <= 2_000 && $0.value.isValid }
        }
        check("onye.playCounts", label: "Lượt nghe", type: [String: Int].self, valid: LocalPlayCounts.valid)
        check("onye.lastListens", label: "Thời gian nghe", type: [String: Double].self, valid: LocalLastListens.valid)
        check("onye.bookmarks", label: "Dấu vị trí", type: [String: Double].self, valid: LocalBookmarks.valid)
        check("onye.podcast.progress", label: "Tiến độ podcast", type: [String: Double].self, valid: PodcastProgress.valid)
        check("onye.smart.collections", label: "Danh sách động", type: [SavedSmartCollection].self, valid: SavedSmartCollectionPolicy.valid)
        check("onye.named.sessions", label: "Phiên đặt tên", type: [NamedPlaybackSession].self, maximum: NamedPlaybackSessions.maximumDataBytes) {
            NamedPlaybackSessions.valid($0) && (try? JSONEncoder().encode($0).count).map { $0 <= NamedPlaybackSessions.maximumDataBytes } == true
        }
        for (key, label, isRecent) in [("onye.favorites", "Yêu thích", false), ("onye.recent", "Lịch sử", true)] {
            if let raw = defaults.object(forKey: key) {
                guard let list = raw as? [String], (isRecent ? backup(recent: list).isValid() : backup(favorites: list).isValid()) else {
                    bad.append(Issue(key: key, label: label)); continue
                }
            }
        }
        for (key, value) in defaults.dictionaryRepresentation() where key.hasPrefix("onye.lrc.") {
            if key.hasPrefix("onye.lrc.offset.") {
                guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                      key.utf8.count <= 4_000, number.doubleValue.isFinite, (-30...30).contains(number.doubleValue) else {
                    bad.append(Issue(key: key, label: "Độ trễ lời")); continue
                }
            } else {
                guard let text = value as? String, key.utf8.count <= 4_000, text.utf8.count <= 1_000_000 else {
                    bad.append(Issue(key: key, label: "Lời bài hát")); continue
                }
            }
        }
        return bad.sorted { $0.key < $1.key }
    }
}
