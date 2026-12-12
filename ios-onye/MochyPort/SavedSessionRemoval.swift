import Foundation

enum SavedSessionRemoval {
    static let key = "onye.session"
    /// Giữ cả giá trị sai kiểu để vẫn có thể dọn phiên bị lỗi sau xác nhận.
    static func token(in defaults: UserDefaults) -> NSObject? {
        defaults.object(forKey: key) as? NSObject
    }
    static func remove(expected: NSObject, in defaults: UserDefaults) -> Bool {
        guard let current = token(in: defaults), current.isEqual(expected) else { return false }
        defaults.removeObject(forKey: key)
        return true
    }
}
