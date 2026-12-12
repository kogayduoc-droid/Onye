import Foundation

enum SmartListenRule: String, CaseIterable, Identifiable {
    case all, never, heard, recent7, recent30, notRecent30
    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "Mọi bài"
        case .never: return "Chưa ghi lượt nghe"
        case .heard: return "Đã ghi lượt nghe"
        case .recent7: return "Đã ghi lượt trong 7 ngày"
        case .recent30: return "Đã ghi lượt trong 30 ngày"
        case .notRecent30: return "Chưa ghi lượt trong 30 ngày"
        }
    }
}

enum SmartCollectionRules {
    static let countThresholds = [0, 1, 3, 5, 10, 25, 50, 100]
    static func matchesMetadata(artist: String?, album: String?, genre: String?,
                                artistNeedle: String, albumNeedle: String, genreNeedle: String) -> Bool {
        LibrarySearch.matches(needle: artistNeedle, fields: [artist ?? ""]) &&
        LibrarySearch.matches(needle: albumNeedle, fields: [album ?? ""]) &&
        LibrarySearch.matches(needle: genreNeedle, fields: [genre ?? ""])
    }

    static func matches(rule: SmartListenRule, count: Int, lastListen: Double?, now: Double) -> Bool {
        guard now.isFinite else { return false }
        let date = lastListen.flatMap { value in
            value.isFinite && value >= 0 && value <= now && value <= LocalLastListens.maximumTimestamp ? value : nil
        }
        switch rule {
        case .all: return true
        case .never: return count <= 0
        case .heard: return count > 0
        case .recent7: return date.map { $0 >= now - 7 * 86_400 } ?? false
        case .recent30: return date.map { $0 >= now - 30 * 86_400 } ?? false
        case .notRecent30: return date.map { $0 < now - 30 * 86_400 } ?? true
        }
    }
}

struct SavedSmartCollection: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var rule: String
    var favoriteOnly: Bool
    var downloadedOnly: Bool
    var sort: String
    var query: String
    // Optional fields allow old saved rule sets and backups to remain readable.
    var artistFilter: String? = nil
    var albumFilter: String? = nil
    var genreFilter: String? = nil
    var minimumPlays: Int? = nil

    var isValid: Bool {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !clean.isEmpty && clean == name && name.count <= 120 && query.utf8.count <= 2_000 &&
            [artistFilter, albumFilter, genreFilter].allSatisfy({ ($0?.utf8.count ?? 0) <= 2_000 }) &&
            (minimumPlays.map { SmartCollectionRules.countThresholds.contains($0) } ?? true) &&
            SmartListenRule(rawValue: rule) != nil && LibrarySort(rawValue: sort) != nil
    }
}

enum SavedSmartCollectionPolicy {
    static let maximum = 100
    static func valid(_ values: [SavedSmartCollection]) -> Bool {
        values.count <= maximum && Set(values.map(\.id)).count == values.count && values.allSatisfy(\.isValid)
    }
}
