import Foundation

/// Một số máy chủ Subsonic trả một đối tượng thay vì mảng khi chỉ có một mục.
struct SubsonicList<Element: Decodable>: Decodable {
    let items: [Element]
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let values = try? container.decode([Element].self) { items = values }
        else { items = [try container.decode(Element.self)] }
    }
}

struct SubsonicDirectoryLink: Decodable, Identifiable {
    let id: String
    let name: String
    init(id: String, name: String) { self.id = id; self.name = name }
    var valid: Bool { !id.isEmpty && id.utf8.count <= 2_000 && !name.isEmpty && name.utf8.count <= 2_000 }
}

struct SubsonicDirectoryChild: Decodable {
    let id: String
    let title: String
    let isDirectory: Bool
    let isVideo: Bool
    let song: SubsonicSong?
    enum CodingKeys: String, CodingKey { case id, title, isDir, isVideo }
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        func flag(_ key: CodingKeys) -> Bool? {
            if let value = try? container.decode(Bool.self, forKey: key) { return value }
            if let value = try? container.decode(String.self, forKey: key) {
                if value.lowercased() == "true" { return true }
                if value.lowercased() == "false" { return false }
            }
            return nil
        }
        // Không coi thiếu isDir là bài hát: tránh đưa thư mục vào luồng phát.
        guard let directory = flag(.isDir) else { throw DecodingError.dataCorruptedError(forKey: .isDir, in: container, debugDescription: "Missing isDir") }
        isDirectory = directory
        isVideo = flag(.isVideo) ?? false
        song = !isDirectory && !isVideo ? try SubsonicSong(from: decoder) : nil
    }
    var directoryLink: SubsonicDirectoryLink? {
        let link = SubsonicDirectoryLink(id: id, name: title)
        return isDirectory && link.valid ? link : nil
    }
}

struct SubsonicDirectoryIndex: Decodable { let artist: SubsonicList<SubsonicDirectoryLink>? }
struct SubsonicIndexes: Decodable {
    let shortcut: SubsonicList<SubsonicDirectoryLink>?
    let index: SubsonicList<SubsonicDirectoryIndex>?
    let child: SubsonicList<SubsonicDirectoryChild>?
}
struct SubsonicDirectory: Decodable {
    let id: String
    let name: String?
    let child: SubsonicList<SubsonicDirectoryChild>?
}
