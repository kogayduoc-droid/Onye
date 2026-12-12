import Foundation

enum LocalGenreKey: Hashable {
    case known(String)
    case unknown
    var label: String {
        switch self {
        case .known(let text): return text
        case .unknown: return "Thể loại không rõ"
        }
    }
}

enum GenreRules {
    static func key(_ raw: String?) -> LocalGenreKey {
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return .unknown }
        return .known(text)
    }
    static func isGenreTag(_ identifier: String) -> Bool {
        let tag = identifier.lowercased()
        return tag.hasSuffix("/tcon") || tag.hasSuffix("/©gen") || tag.hasSuffix("/genre")
    }
    static func less(_ left: LocalGenreKey, _ right: LocalGenreKey) -> Bool {
        switch (left, right) {
        case (.known, .unknown): return true
        case (.unknown, _): return false
        case (_, .unknown): return false
        case (.known(let a), .known(let b)):
            let result = a.localizedStandardCompare(b)
            return result == .orderedSame ? a < b : result == .orderedAscending
        }
    }
}
