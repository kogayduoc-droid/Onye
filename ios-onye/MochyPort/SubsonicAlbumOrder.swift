import Foundation

enum SubsonicAlbumOrder: String, CaseIterable, Identifiable {
    case newest, highest, frequent, recent, starred, alphabeticalByName, alphabeticalByArtist
    var id: String { rawValue }
    var label: String {
        switch self {
        case .newest: return "Mới thêm"
        case .highest: return "Đánh giá cao"
        case .frequent: return "Nghe nhiều"
        case .recent: return "Nghe gần đây"
        case .starred: return "Đã yêu thích"
        case .alphabeticalByName: return "Theo tên album"
        case .alphabeticalByArtist: return "Theo tên nghệ sĩ"
        }
    }
    func parameters(offset: Int) -> [URLQueryItem] {
        [URLQueryItem(name: "type", value: rawValue), URLQueryItem(name: "size", value: "50"),
         URLQueryItem(name: "offset", value: String(max(0, offset)))]
    }
}

/// Bộ lọc bất biến được giữ lại trong suốt quá trình phân trang.
enum SubsonicAlbumFilter {
    case order(SubsonicAlbumOrder)
    case years(Int, Int)
    case genre(String)

    var title: String {
        switch self {
        case .order(let order): return order.label
        case .years(let from, let to): return "Năm \(from)–\(to)"
        case .genre(let name): return "Thể loại · " + name
        }
    }

    func parameters(offset: Int) -> [URLQueryItem]? {
        let page = [URLQueryItem(name: "size", value: "50"), URLQueryItem(name: "offset", value: String(max(0, offset)))]
        switch self {
        case .order(let order): return order.parameters(offset: offset)
        case .years(let from, let to):
            guard (1...9999).contains(from), (1...9999).contains(to) else { return nil }
            return [URLQueryItem(name: "type", value: "byYear"), URLQueryItem(name: "fromYear", value: String(from)),
                    URLQueryItem(name: "toYear", value: String(to))] + page
        case .genre(let name):
            guard SubsonicGenrePolicy.valid(name) else { return nil }
            return [URLQueryItem(name: "type", value: "byGenre"), URLQueryItem(name: "genre", value: name)] + page
        }
    }
}
