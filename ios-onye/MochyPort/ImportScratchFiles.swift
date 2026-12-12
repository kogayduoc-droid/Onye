import Foundation

struct ImportScratchFile: Identifiable, Equatable {
    let name: String
    let size: Int64
    let modified: Date
    let device: UInt64
    let inode: UInt64
    var id: String { name }
}

enum ImportScratchFiles {
    static let prefix = ".import-"
    static let minimumAge: TimeInterval = 7 * 24 * 60 * 60
    static let displayLimit = 100
    enum Failure: Error { case changed, unavailable }

    static func candidate(_ url: URL, now: Date) -> ImportScratchFile? {
        let name = url.lastPathComponent
        // Tạo URL mới để tránh tái sử dụng resource values đã cache ở lần quét trước.
        let freshURL = URL(fileURLWithPath: url.path)
        guard name.hasPrefix(prefix), UUID(uuidString: String(name.dropFirst(prefix.count))) != nil,
              let values = try? freshURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]),
              values.isRegularFile == true, values.isSymbolicLink != true,
              let size = values.fileSize, size >= 0, let modified = values.contentModificationDate,
              let attributes = try? FileManager.default.attributesOfItem(atPath: freshURL.path),
              let device = attributes[.systemNumber] as? NSNumber,
              let inode = attributes[.systemFileNumber] as? NSNumber else { return nil }
        let age = now.timeIntervalSince(modified)
        guard age.isFinite, age >= minimumAge else { return nil }
        return ImportScratchFile(name: name, size: Int64(size), modified: modified,
                                 device: device.uint64Value, inode: inode.uint64Value)
    }

    static func scan(directory: URL, now: Date = Date()) throws -> (files: [ImportScratchFile], truncated: Bool) {
        let urls = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        var found: [ImportScratchFile] = []
        for url in urls {
            guard let item = candidate(url, now: now) else { continue }
            found.append(item)
            if found.count > displayLimit { return (Array(found.prefix(displayLimit)), true) }
        }
        return (found.sorted { $0.name < $1.name }, false)
    }

    static func remove(_ item: ImportScratchFile, directory: URL, now: Date = Date()) throws {
        // Không chấp nhận tên đường dẫn hoặc snapshot bị thay đổi sau khi xem.
        guard item.name.hasPrefix(prefix), UUID(uuidString: String(item.name.dropFirst(prefix.count))) != nil else { throw Failure.changed }
        let url = directory.appendingPathComponent(item.name, isDirectory: false)
        guard let current = candidate(url, now: now), current == item else { throw Failure.changed }
        do { try FileManager.default.removeItem(at: url) } catch { throw Failure.unavailable }
    }
}
