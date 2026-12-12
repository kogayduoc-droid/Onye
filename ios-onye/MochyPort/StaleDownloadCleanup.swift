import Foundation

/// Chỉ dọn tệp tạm do BoundedDownload đặt tên; không quét thư viện người dùng.
enum StaleDownloadCleanup {
    static let prefix = "onye-download-"
    static let minimumAge: TimeInterval = 7 * 24 * 60 * 60
    static let maximumRemovals = 100

    static func eligible(name: String, modified: Date?, now: Date) -> Bool {
        guard name.hasPrefix(prefix), UUID(uuidString: String(name.dropFirst(prefix.count))) != nil,
              let modified = modified else { return false }
        let age = now.timeIntervalSince(modified)
        return age.isFinite && age >= minimumAge
    }

    @discardableResult static func clean(directory: URL, now: Date = Date(), manager: FileManager = .default) -> Int {
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey]
        guard let urls = try? manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys) else { return 0 }
        var removed = 0
        for url in urls {
            guard removed < maximumRemovals else { break }
            guard url.lastPathComponent.hasPrefix(prefix),
                  let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true, values.isSymbolicLink != true,
                  eligible(name: url.lastPathComponent, modified: values.contentModificationDate, now: now) else { continue }
            do { try manager.removeItem(at: url); removed += 1 } catch { continue }
        }
        return removed
    }
}
