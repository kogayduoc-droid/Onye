import Foundation

enum PlaylistCoverStyle: String, CaseIterable, Identifiable {
    case gradient, bloom, backdrop, photo
    var id: String { rawValue }
    var label: String {
        switch self {
        case .gradient: return "Chuyển màu"
        case .bloom: return "Vòng màu"
        case .backdrop: return "Nền hình học"
        case .photo: return "Ảnh tùy chọn"
        }
    }
    static func effective(_ raw: String?) -> PlaylistCoverStyle { raw.flatMap(Self.init(rawValue:)) ?? .gradient }
    static func valid(_ raw: String?) -> Bool { raw == nil || raw.flatMap(Self.init(rawValue:)) != nil }
    static func filename(_ id: UUID) -> String { id.uuidString.lowercased() + ".jpg" }
    static func duplicate(_ raw: String?) -> String? { effective(raw) == .photo ? nil : raw }
}

enum PlaylistCoverToken: Equatable {
    case missing
    case bytes(Data)
    case unreadable
}


enum PlaylistCoverPolicy {
    static func sameTarget(_ current: LocalPlaylist, _ expected: LocalPlaylist) -> Bool {
        current.id == expected.id && current.name == expected.name && current.trackIDs == expected.trackIDs && current.coverStyle == expected.coverStyle
    }
}
