import Foundation

struct SubsonicGenre: Decodable, Identifiable {
    let value: String
    let songCount: Int?
    let albumCount: Int?
    var id: String { value }
}

enum SubsonicGenrePolicy {
    static func valid(_ name: String) -> Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.utf8.count <= 2_000
    }
    static func parameters(genre: String, offset: Int) -> [URLQueryItem]? {
        guard valid(genre) else { return nil }
        return [URLQueryItem(name: "genre", value: genre), URLQueryItem(name: "count", value: "50"),
                URLQueryItem(name: "offset", value: String(max(0, offset)))]
    }
}
