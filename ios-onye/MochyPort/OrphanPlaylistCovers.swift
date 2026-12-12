import Foundation

struct OrphanPlaylistCover: Identifiable, Equatable {
    let playlistID: UUID
    let filename: String
    let size: Int64
    let modified: Date
    var id: String { filename }
}

enum OrphanPlaylistCovers {
    static let minimumAge: TimeInterval = 7 * 24 * 60 * 60
    static let displayLimit = 100
    enum Failure: Error { case changed, unavailable }

    static func candidate(_ url: URL, referenced: Set<UUID>, now: Date) -> OrphanPlaylistCover? {
        let filename = url.lastPathComponent
        guard filename.hasSuffix(".jpg"), let id = UUID(uuidString: String(filename.dropLast(4))),
              filename == PlaylistCoverStyle.filename(id), !referenced.contains(id),
              let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]),
              values.isRegularFile == true, values.isSymbolicLink != true,
              let size = values.fileSize, size >= 0, let modified = values.contentModificationDate else { return nil }
        let age = now.timeIntervalSince(modified)
        guard age.isFinite, age >= minimumAge else { return nil }
        return OrphanPlaylistCover(playlistID: id, filename: filename, size: Int64(size), modified: modified)
    }

    static func scan(directory: URL, referenced: Set<UUID>, now: Date = Date()) throws -> (files: [OrphanPlaylistCover], truncated: Bool) {
        guard FileManager.default.fileExists(atPath: directory.path) else { return ([], false) }
        let urls = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        var results: [OrphanPlaylistCover] = []
        for url in urls {
            guard let file = candidate(url, referenced: referenced, now: now) else { continue }
            results.append(file)
            if results.count > displayLimit { return (Array(results.prefix(displayLimit)), true) }
        }
        return (results.sorted { $0.filename < $1.filename }, false)
    }

    static func remove(_ item: OrphanPlaylistCover, directory: URL, now: Date = Date()) throws {
        guard item.filename == PlaylistCoverStyle.filename(item.playlistID) else { throw Failure.changed }
        let url = directory.appendingPathComponent(item.filename, isDirectory: false)
        guard candidate(url, referenced: [], now: now) == item else { throw Failure.changed }
        do { try FileManager.default.removeItem(at: url) } catch { throw Failure.unavailable }
    }
}
