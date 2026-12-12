import Foundation

enum LocalArtistKey: Hashable {
    case known(String)
    case unknown

    var displayName: String {
        switch self {
        case .known(let name): return name
        case .unknown: return "Nghệ sĩ không rõ"
        }
    }
}

enum ArtistRules {
    /// Giữ nguyên tên nghệ sĩ nhiều người; không tự tách hoặc gộp các tag khác nhau.
    static func key(_ raw: String?) -> LocalArtistKey {
        guard let name = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return .unknown }
        return .known(name)
    }

    static func less(_ lhs: LocalArtistKey, _ rhs: LocalArtistKey) -> Bool {
        switch (lhs, rhs) {
        case (.known, .unknown): return true
        case (.unknown, _): return false
        case (_, .unknown): return false
        case (.known(let left), .known(let right)):
            let result = left.localizedStandardCompare(right)
            return result == .orderedSame ? left < right : result == .orderedAscending
        }
    }
}
