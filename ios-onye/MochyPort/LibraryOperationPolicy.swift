import Foundation

/// Bảo vệ việc thay thế metadata khi công việc nhập hoặc tải chưa kết thúc.
enum LibraryOperationPolicy {
    static func canRestore(isImporting: Bool, isDownloading: Bool, isBulkDownloading: Bool) -> Bool {
        !isImporting && !isDownloading && !isBulkDownloading
    }
    static func canManuallyRefresh(isImporting: Bool, isDownloading: Bool, isBulkDownloading: Bool) -> Bool {
        !isImporting && !isDownloading && !isBulkDownloading
    }
    static func canBeginBulk(isImporting: Bool, isDownloading: Bool, isBulkDownloading: Bool) -> Bool {
        !isImporting && !isDownloading && !isBulkDownloading
    }
    static func canBeginImport(isImporting: Bool, isDownloading: Bool, isBulkDownloading: Bool) -> Bool {
        !isImporting && !isDownloading && !isBulkDownloading
    }
    // Tải đơn cũng được gọi bên trong lô; trạng thái lô được kiểm soát ở caller.
    static func canBeginDownload(isImporting: Bool, isDownloading: Bool) -> Bool {
        !isImporting && !isDownloading
    }
}
