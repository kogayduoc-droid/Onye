import Foundation
import CoreFoundation

enum StorageRecovery {
    /// So sánh cả kiểu NSNumber: NSDictionary.isEqual có thể coi true và 1 là bằng nhau.
    static func sameValue(_ left: Any, _ right: Any, depth: Int = 0) -> Bool {
        guard depth <= 24 else { return false }
        if let a = left as? Data, let b = right as? Data { return a == b }
        if let a = left as? String, let b = right as? String { return a == b }
        if let a = left as? Date, let b = right as? Date { return a == b }
        if let a = left as? NSNumber, let b = right as? NSNumber {
            return CFGetTypeID(a) == CFGetTypeID(b) && String(cString: a.objCType) == String(cString: b.objCType) && a.isEqual(to: b)
        }
        if let a = left as? [Any], let b = right as? [Any] {
            return a.count == b.count && zip(a, b).allSatisfy { sameValue($0.0, $0.1, depth: depth + 1) }
        }
        if let a = left as? [String: Any], let b = right as? [String: Any] {
            return a.count == b.count && a.allSatisfy { key, value in
                guard let other = b[key] else { return false }
                return sameValue(value, other, depth: depth + 1)
            }
        }
        return false
    }

    /// Không xóa nếu dữ liệu hoặc tập khóa lỗi khác với bản đã xuất để người dùng lưu.
    static func matches(defaults: UserDefaults, expectedSnapshot: NSDictionary, expectedKeys: Set<String>) -> Bool {
        !expectedKeys.isEmpty && sameValue(RawStorageArchive.snapshot(defaults: defaults), expectedSnapshot) &&
            Set(BackupStorageAudit.issues(defaults: defaults).map(\.key)) == expectedKeys
    }
    static func clearFaults(defaults: UserDefaults, expectedSnapshot: NSDictionary, expectedKeys: Set<String>) -> Bool {
        guard matches(defaults: defaults, expectedSnapshot: expectedSnapshot, expectedKeys: expectedKeys) else { return false }
        for key in expectedKeys { defaults.removeObject(forKey: key) }
        return true
    }
}
