import Foundation

struct AudioDeletionImpact: Equatable {
    let playlists: Int
    let namedSessions: Int
    let favorite: Bool
    let bookmark: Bool
    let lyrics: Bool
    let overrides: Bool
}

enum AudioDeletionImpactPolicy {
    static let maximumReferences = 200_000
    /// Không dùng bản đếm để chứng minh dữ liệu không đổi: chỉ bắt được một số thay đổi.
    static func summaryStillMatches(_ expected: AudioDeletionImpact?, _ current: AudioDeletionImpact?) -> Bool {
        guard let expected = expected, let current = current else { return false }
        return expected == current
    }
    static func description(_ impact: AudioDeletionImpact?) -> String {
        guard let impact = impact else { return "Không thể thống kê toàn bộ liên kết trong giới hạn; không thể chọn xóa cả dữ liệu liên quan, nhưng vẫn có thể chọn chỉ xóa tệp." }
        var details: [String] = []
        if impact.favorite { details.append("yêu thích") }
        if impact.bookmark { details.append("dấu") }
        if impact.lyrics { details.append("lời") }
        if impact.overrides { details.append("metadata tùy chỉnh") }
        let extra = details.isEmpty ? "không phát hiện mục tùy chỉnh được kiểm tra" : details.joined(separator: ", ")
        return "Khi mở xác nhận: \(impact.playlists) playlist, \(impact.namedSessions) phiên đặt tên, \(extra). Phiên đặt tên vẫn giữ tham chiếu thiếu kể cả khi chọn xóa dữ liệu liên quan."
    }

    /// Báo cáo ảnh hưởng tại thời điểm chụp, không khẳng định dữ liệu sẽ không thay đổi.
    static func capture(id: String, playlists: [LocalPlaylist], sessions: [NamedPlaybackSession],
                        favorites: Set<String>, bookmarks: [String: Double], hasLyrics: Bool, hasOverrides: Bool) -> AudioDeletionImpact? {
        guard !id.isEmpty, playlists.count <= PlaylistPolicy.maximumPlaylists, sessions.count <= NamedPlaybackSessions.maximum else { return nil }
        var references = 0, playlistCount = 0, sessionCount = 0
        for playlist in playlists {
            guard playlist.trackIDs.count <= maximumReferences - references else { return nil }
            references += playlist.trackIDs.count
            if playlist.trackIDs.contains(id) { playlistCount += 1 }
        }
        for session in sessions {
            guard session.snapshot.queueIDs.count <= maximumReferences - references else { return nil }
            references += session.snapshot.queueIDs.count
            if session.snapshot.queueIDs.contains(id) { sessionCount += 1 }
        }
        return AudioDeletionImpact(playlists: playlistCount, namedSessions: sessionCount,
                                   favorite: favorites.contains(id), bookmark: bookmarks[id] != nil,
                                   lyrics: hasLyrics, overrides: hasOverrides)
    }
}
