import Foundation

enum SubsonicRecommendations {
    case similar(artistID: String)
    case top(artistName: String)

    var endpoint: String {
        switch self { case .similar: return "getSimilarSongs2"; case .top: return "getTopSongs" }
    }
    var parameters: [URLQueryItem]? {
        let key: String
        let value: String
        switch self {
        case .similar(let id): key = "id"; value = id
        case .top(let name): key = "artist"; value = name
        }
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, value.utf8.count <= 2_000 else { return nil }
        return [URLQueryItem(name: key, value: value), URLQueryItem(name: "count", value: "50")]
    }
}
