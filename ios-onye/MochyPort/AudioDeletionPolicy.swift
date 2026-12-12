import Foundation

struct AudioDeletionSnapshot: Equatable {
    let url: URL
    let size: UInt64
    let modified: Date
    let device: UInt64
    let inode: UInt64
}

enum AudioDeletionMode {
    case fileOnly
    case fileAndAssociatedData

    var removesAssociatedData: Bool { self == .fileAndAssociatedData }
}

struct AudioDeletionDraft {
    let track: Track
    let snapshot: AudioDeletionSnapshot
    let impact: AudioDeletionImpact?
}

enum AudioDeletionPolicy {
    /// Chỉ nhận tệp thường trong thư viện và cần đủ thông tin để phát hiện thay thế tệp.
    static func capture(_ url: URL, folder: URL) -> AudioDeletionSnapshot? {
        guard AudioLibraryScan.isAvailable(url, in: folder) else { return nil }
        let expected = folder.appendingPathComponent(url.lastPathComponent, isDirectory: false).standardizedFileURL
        guard let values = try? FileManager.default.attributesOfItem(atPath: expected.path),
              let type = values[.type] as? FileAttributeType, type == .typeRegular,
              let size = values[.size] as? NSNumber, size.int64Value >= 0,
              let modified = values[.modificationDate] as? Date,
              let device = values[.systemNumber] as? NSNumber,
              let inode = values[.systemFileNumber] as? NSNumber else { return nil }
        return AudioDeletionSnapshot(url: expected, size: size.uint64Value, modified: modified,
                                     device: device.uint64Value, inode: inode.uint64Value)
    }
    static func matches(_ snapshot: AudioDeletionSnapshot, folder: URL) -> Bool {
        capture(snapshot.url, folder: folder) == snapshot
    }
}
