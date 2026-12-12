import Foundation

/// search3 phân trang nghệ sĩ, album và bài hát độc lập.
enum SubsonicSearchParameters {
    enum Page { case initial, songs(Int), albums(Int), artists(Int) }
    static let songPageSize = 50
    static let otherPageSize = 20

    static func make(query: String, page: Page) -> [URLQueryItem] {
        var artistCount = 0, albumCount = 0, songCount = 0
        var artistOffset = 0, albumOffset = 0, songOffset = 0
        switch page {
        case .initial:
            artistCount = otherPageSize; albumCount = otherPageSize; songCount = songPageSize
        case .songs(let offset): songCount = songPageSize; songOffset = max(0, offset)
        case .albums(let offset): albumCount = otherPageSize; albumOffset = max(0, offset)
        case .artists(let offset): artistCount = otherPageSize; artistOffset = max(0, offset)
        }
        return [URLQueryItem(name: "query", value: query),
                URLQueryItem(name: "artistCount", value: String(artistCount)),
                URLQueryItem(name: "artistOffset", value: String(artistOffset)),
                URLQueryItem(name: "albumCount", value: String(albumCount)),
                URLQueryItem(name: "albumOffset", value: String(albumOffset)),
                URLQueryItem(name: "songCount", value: String(songCount)),
                URLQueryItem(name: "songOffset", value: String(songOffset))]
    }
}
