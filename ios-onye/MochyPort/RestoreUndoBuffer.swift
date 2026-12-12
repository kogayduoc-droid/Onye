import Foundation

/// Bản tạm chỉ sống trong màn hình sao lưu, không ghi ra tệp hoặc UserDefaults.
struct RestoreUndoBuffer {
    private var data: Data?
    var canUndo: Bool { data != nil }

    mutating func save(_ snapshot: Data) throws {
        guard snapshot.count <= 10_000_000 else { throw BoundedFileReader.Failure.tooLarge }
        let backup = try JSONDecoder().decode(LibraryBackup.self, from: snapshot)
        guard backup.isValid() else { throw BackupFileReader.Failure.invalid }
        data = snapshot
    }

    func backup() throws -> LibraryBackup? {
        guard let data = data else { return nil }
        let backup = try JSONDecoder().decode(LibraryBackup.self, from: data)
        guard backup.isValid() else { throw BackupFileReader.Failure.invalid }
        return backup
    }

    mutating func clear() { data = nil }
}
