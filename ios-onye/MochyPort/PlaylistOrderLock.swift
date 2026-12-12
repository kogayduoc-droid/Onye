import Foundation

/// Khóa kéo thả thủ công dùng chung cho các playlist cục bộ, không khóa thao tác khác.
enum PlaylistOrderLock {
    static let key = "onye.playlist.orderLocked"

    static func isLocked(defaults: UserDefaults) -> Bool {
        guard let value = defaults.object(forKey: key) as? Bool else { return true }
        return value
    }

    static func canDrag(locked: Bool, searching: Bool) -> Bool {
        !locked && !searching
    }
}
