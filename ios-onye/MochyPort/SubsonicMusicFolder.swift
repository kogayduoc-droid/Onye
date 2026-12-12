import Foundation

struct SubsonicMusicFolder: Decodable, Identifiable {
    let id: String
    let name: String
    enum CodingKeys: String, CodingKey { case id, name }
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let value = try? container.decode(String.self, forKey: .id) { id = value }
        else { id = String(try container.decode(Int.self, forKey: .id)) }
        name = try container.decode(String.self, forKey: .name)
    }
    var isValid: Bool {
        !id.isEmpty && id.utf8.count <= 2_000 && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.utf8.count <= 2_000
    }
}

struct SubsonicMusicFolders: Decodable { let musicFolder: [SubsonicMusicFolder]? }

enum SubsonicFolderPolicy {
    // Chỉ thêm musicFolderId cho các endpoint có tham số được tài liệu hóa.
    private static let scopedEndpoints = Set(["search3", "getAlbumList2", "getArtists", "getIndexes", "getRandomSongs", "getStarred2", "getSongsByGenre"])
    static func supports(_ endpoint: String) -> Bool { scopedEndpoints.contains(endpoint) }
    static func parameters(_ base: [URLQueryItem], endpoint: String, folder: String?) -> [URLQueryItem] {
        guard supports(endpoint), let folder = folder, !folder.isEmpty,
              !base.contains(where: { $0.name.caseInsensitiveCompare("musicFolderId") == .orderedSame }) else { return base }
        return base + [URLQueryItem(name: "musicFolderId", value: folder)]
    }
}
