import Foundation

enum BackupRestorePolicy {
    /// Trường không có trong bản sao cũ không được hiểu là yêu cầu xóa.
    /// Mảng/từ điển rỗng được khai báo rõ vẫn thay thế dữ liệu hiện tại.
    static func replacement<T>(_ incoming: T?, keeping current: T) -> T {
        incoming ?? current
    }
}
