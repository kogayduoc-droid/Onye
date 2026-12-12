import Foundation

enum SubsonicFavoriteTarget {
    case album(String)
    case artist(String)

    var parameter: URLQueryItem? {
        let name: String
        let id: String
        switch self {
        case .album(let value): name = "albumId"; id = value
        case .artist(let value): name = "artistId"; id = value
        }
        guard !id.isEmpty, id.utf8.count <= 2_000 else { return nil }
        return URLQueryItem(name: name, value: id)
    }
}
