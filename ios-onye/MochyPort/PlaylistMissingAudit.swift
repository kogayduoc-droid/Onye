import Foundation

struct PlaylistMissingAuditGroup: Identifiable {
    let id: UUID
    let name: String
    let missing: [String]
}

struct PlaylistMissingAuditSnapshot {
    let generatedAt: Date
    let groups: [PlaylistMissingAuditGroup]
    let scannedPlaylists: Int
    let scannedReferences: Int
    let missingReferences: Int
    let uniqueMissing: Int
}

enum PlaylistMissingAudit {
    static let maximumReferences = 200_000
    static let maximumMissing = 20_000
    static let maximumBytes = 10_000_000

    // Không trả bản chụp một phần: giới hạn bị vượt phải báo lỗi rõ ràng.
    static func make(playlists: [LocalPlaylist], available: Set<String>, now: Date = Date()) -> PlaylistMissingAuditSnapshot? {
        guard playlists.count <= PlaylistPolicy.maximumPlaylists else { return nil }
        var groups: [PlaylistMissingAuditGroup] = []
        var scanned = 0, missingCount = 0
        var unique = Set<String>()
        for playlist in playlists {
            guard playlist.trackIDs.count <= PlaylistPolicy.maximumTracks,
                  playlist.trackIDs.count <= maximumReferences - scanned else { return nil }
            scanned += playlist.trackIDs.count
            var missing: [String] = []
            for id in playlist.trackIDs where !available.contains(id) {
                guard missingCount < maximumMissing else { return nil }
                missingCount += 1
                missing.append(id)
                unique.insert(id)
            }
            if !missing.isEmpty { groups.append(PlaylistMissingAuditGroup(id: playlist.id, name: playlist.name, missing: missing)) }
        }
        return PlaylistMissingAuditSnapshot(generatedAt: now, groups: groups, scannedPlaylists: playlists.count,
            scannedReferences: scanned, missingReferences: missingCount, uniqueMissing: unique.count)
    }

    static func csv(_ snapshot: PlaylistMissingAuditSnapshot) -> Data? {
        let date = ISO8601DateFormatter().string(from: snapshot.generatedAt)
        var data = Data([0xef, 0xbb, 0xbf])
        data.append(Data("playlist_id,playlist,ten_tep_thieu,chup_luc_utc\r\n".utf8))
        var count = 0
        for group in snapshot.groups {
            for id in group.missing {
                count += 1
                guard count <= maximumMissing, group.name.utf8.count <= 8_000, id.utf8.count <= 8_000 else { return nil }
                let line = Data(([group.id.uuidString, group.name, id, date].map(ListeningReport.cell).joined(separator: ",") + "\r\n").utf8)
                guard line.count <= maximumBytes - data.count else { return nil }
                data.append(line)
            }
        }
        return data
    }
}
