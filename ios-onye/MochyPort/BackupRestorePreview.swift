import Foundation

struct BackupRestorePreview {
    let playlists: Int
    let favorites: Int
    let lyricEntries: Int
    let missingLocalFiles: Int

    static func make(from backup: LibraryBackup, availableIDs: Set<String>) -> BackupRestorePreview {
        var referenced = Set(backup.favorites)
        referenced.formUnion(backup.recentIDs)
        referenced.formUnion(backup.offlineInfo.keys)
        if let overrides = backup.trackOverrides { referenced.formUnion(overrides.keys) }
        if let counts = backup.playCounts { referenced.formUnion(counts.keys) }
        if let times = backup.lastListens { referenced.formUnion(times.keys) }
        if let bookmarks = backup.bookmarks { referenced.formUnion(bookmarks.keys) }
        if let sessions = backup.namedSessions { for session in sessions { referenced.formUnion(session.snapshot.queueIDs) } }
        for playlist in backup.playlists { referenced.formUnion(playlist.trackIDs) }
        return BackupRestorePreview(playlists: backup.playlists.count, favorites: backup.favorites.count,
                                    lyricEntries: backup.lyrics.count, missingLocalFiles: referenced.subtracting(availableIDs).count)
    }
}

enum BackupFileReader {
    enum Failure: Error { case empty, invalid, coordination }
    static func read(_ url: URL) throws -> LibraryBackup {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var coordinatorError: NSError?
        var readResult: Result<Data, Error>?
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordinatorError) { readable in
            readResult = Result { try BoundedFileReader.read(readable, maximum: 10_000_000) }
        }
        if let error = coordinatorError { throw error }
        guard let result = readResult else { throw Failure.coordination }
        let data = try result.get()
        guard !data.isEmpty else { throw Failure.empty }
        let backup = try JSONDecoder().decode(LibraryBackup.self, from: data)
        guard backup.isValid() else { throw Failure.invalid }
        return backup
    }
}
