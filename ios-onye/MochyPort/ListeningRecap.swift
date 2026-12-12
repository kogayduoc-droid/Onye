import Foundation

struct RecapTrack {
    let id: String
    let artist: String?
    let album: String?
    let albumArtist: String?
    let count: Int
    let lastListen: Double?
}

struct RecapArtist: Identifiable {
    let id: LocalArtistKey
    let plays: Int64
    let songs: Int
    let lastListen: Double?
}

struct RecapAlbum: Identifiable {
    let id: AlbumGroupKey
    let plays: Int64
    let songs: Int
    let lastListen: Double?
}

struct ListeningRecap {
    let countedSongs: Int
    let plays: Int64
    let artists: [RecapArtist]
    let albums: [RecapAlbum]
    let missingCountEntries: Int
    let generatedAt: Date
}

enum ListeningRecapPolicy {
    static let displayedGroups = 20
    private struct Accumulator {
        var plays: Int64 = 0
        var songs = 0
        var lastListen: Double?
        mutating func add(_ row: RecapTrack) {
            plays += Int64(row.count)
            songs += 1
            if let date = row.lastListen, date.isFinite, (0...LocalLastListens.maximumTimestamp).contains(date) {
                lastListen = max(lastListen ?? date, date)
            }
        }
    }
    static func make(rows: [RecapTrack], missingCountEntries: Int, now: Date = Date()) -> ListeningRecap? {
        guard rows.count <= LocalPlayCounts.maximumEntries, missingCountEntries >= 0,
              Set(rows.map(\.id)).count == rows.count,
              rows.allSatisfy({ !$0.id.isEmpty && (1...LocalPlayCounts.maximumCount).contains($0.count) }) else { return nil }
        var artists: [LocalArtistKey: Accumulator] = [:]
        var albums: [AlbumGroupKey: Accumulator] = [:]
        var total: Int64 = 0
        for row in rows {
            total += Int64(row.count)
            let artistKey = ArtistRules.key(row.artist)
            let albumKey = AlbumGrouping.key(album: row.album, albumArtist: row.albumArtist, artist: row.artist)
            artists[artistKey, default: Accumulator()].add(row)
            albums[albumKey, default: Accumulator()].add(row)
        }
        let topArtists = artists.map { RecapArtist(id: $0.key, plays: $0.value.plays, songs: $0.value.songs, lastListen: $0.value.lastListen) }
            .sorted { $0.plays == $1.plays ? ArtistRules.less($0.id, $1.id) : $0.plays > $1.plays }
        let topAlbums = albums.map { RecapAlbum(id: $0.key, plays: $0.value.plays, songs: $0.value.songs, lastListen: $0.value.lastListen) }
            .sorted { $0.plays == $1.plays ? AlbumGrouping.less($0.id, $1.id) : $0.plays > $1.plays }
        return ListeningRecap(countedSongs: rows.count, plays: total, artists: Array(topArtists.prefix(displayedGroups)),
                              albums: Array(topAlbums.prefix(displayedGroups)), missingCountEntries: missingCountEntries, generatedAt: now)
    }
}
