import Foundation

/// Giới hạn metadata từ máy chủ để dữ liệu có thể được đưa vào bản sao lưu.
enum OfflineMetadataPolicy {
    static let maximumBytes = 2_000

    static func bounded(_ value: String?) -> String? {
        guard let value = value else { return nil }
        var result = ""
        var size = 0
        for character in value {
            let part = String(character)
            let bytes = part.utf8.count
            if size + bytes > maximumBytes { break }
            result.append(character)
            size += bytes
        }
        return result
    }

    static func sanitize(_ info: OfflineTrackInfo) -> OfflineTrackInfo {
        OfflineTrackInfo(title: bounded(info.title) ?? "", artist: bounded(info.artist), album: bounded(info.album),
                         sourceKey: bounded(info.sourceKey), genre: bounded(info.genre))
    }
}
