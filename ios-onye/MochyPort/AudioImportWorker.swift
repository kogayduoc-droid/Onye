import Foundation
import Darwin

struct AudioImportReport {
    var imported = 0
    var skipped = 0
    var unsupported = 0
    var renamed = 0
    var failures: [String] = []
    var failureCount = 0
    var scanWarning: String?
    var cancelled = false
    var copiedFiles: [(source: URL, filename: String)] = []
    var sidecarLyrics: [String: String] = [:]
    var sidecarFailures = 0
    var sidecarAmbiguous = 0
    var sidecarWarning: String?
}

struct AudioFolderScan {
    let files: [URL]
    let sidecars: [URL]
    let sidecarsTruncated: Bool
    let truncated: Bool
    let inaccessible: Int
    let cancelled: Bool
}

/// Cờ hủy an toàn giữa luồng giao diện và công việc sao chép nền.
final class ImportCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    func cancel() { lock.lock(); cancelled = true; lock.unlock() }
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
}

enum AudioImportWorker {
    static let maximumSelectedFiles = 1_000
    static let maximumDisplayedFailures = 20
    static let maximumFileBytes: Int64 = 2_000_000_000

    enum CopyFailure: LocalizedError {
        case tooLarge, cancelled, invalidFile, empty, cannotCreate, changed
        var errorDescription: String? {
            switch self {
            case .tooLarge: return "Tệp lớn hơn giới hạn nhập 2 GB."
            case .cancelled: return "Đã hủy sao chép."
            case .invalidFile: return "Không phải tệp thường hoặc là symbolic link."
            case .empty: return "Tệp rỗng."
            case .cannotCreate: return "Không tạo được tệp tạm."
            case .changed: return "Tệp nguồn đã thay đổi trong lúc sao chép; hãy thử nhập lại."
            }
        }
    }

    private struct FileIdentity: Equatable {
        let device: UInt64
        let inode: UInt64
    }

    private static func identity(_ url: URL) -> FileIdentity? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let device = attrs[.systemNumber] as? NSNumber,
              let inode = attrs[.systemFileNumber] as? NSNumber else { return nil }
        return FileIdentity(device: device.uint64Value, inode: inode.uint64Value)
    }

    /// Ghi tệp tạm theo khối, giới hạn dữ liệu thực đọc; caller dọn tệp khi lỗi.
    static func copyBounded(from source: URL, to destination: URL, maximumBytes: Int64 = maximumFileBytes,
                            cancellation: ImportCancellation? = nil, onCreated: () -> Void = {}, onChunk: () -> Void = {}) throws {
        guard maximumBytes > 0 else { throw CopyFailure.tooLarge }
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
        let values = try URL(fileURLWithPath: source.path).resourceValues(forKeys: keys)
        let originalIdentity = identity(source)
        guard values.isRegularFile == true, values.isSymbolicLink != true else { throw CopyFailure.invalidFile }
        if let size = values.fileSize, Int64(size) > maximumBytes { throw CopyFailure.tooLarge }
        // O_EXCL ngăn ghi đè cả tệp và symbolic link có sẵn tại tên tạm.
        let descriptor = open(destination.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, mode_t(0o600))
        guard descriptor >= 0 else { throw CopyFailure.cannotCreate }
        let output = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        onCreated()
        defer { try? output.close() }
        // Mở chính tệp nguồn không theo symlink và không chờ FIFO nếu đường dẫn
        // bị thay sau khi đọc metadata. Kiểm tra identity của descriptor thực mở.
        let sourceDescriptor = open(source.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard sourceDescriptor >= 0 else { throw CopyFailure.changed }
        let input = FileHandle(fileDescriptor: sourceDescriptor, closeOnDealloc: true)
        defer { try? input.close() }
        var sourceStat = stat()
        guard fstat(sourceDescriptor, &sourceStat) == 0,
              (sourceStat.st_mode & mode_t(S_IFMT)) == mode_t(S_IFREG) else { throw CopyFailure.invalidFile }
        let openedIdentity = FileIdentity(device: UInt64(truncatingIfNeeded: sourceStat.st_dev),
                                          inode: UInt64(truncatingIfNeeded: sourceStat.st_ino))
        if let originalIdentity = originalIdentity, openedIdentity != originalIdentity { throw CopyFailure.changed }
        var total: Int64 = 0
        while true {
            if cancellation?.isCancelled == true { throw CopyFailure.cancelled }
            guard let chunk = try input.read(upToCount: 1_048_576), !chunk.isEmpty else { break }
            guard Int64(chunk.count) <= maximumBytes - total else { throw CopyFailure.tooLarge }
            try output.write(contentsOf: chunk)
            total += Int64(chunk.count)
            onChunk()
        }
        if cancellation?.isCancelled == true { throw CopyFailure.cancelled }
        // Đọc metadata mới, không dùng URLResourceValues được cache trên URL cũ.
        let after = try URL(fileURLWithPath: source.path).resourceValues(forKeys: keys)
        guard after.isRegularFile == true, after.isSymbolicLink != true else { throw CopyFailure.changed }
        // Nếu không lấy được identity ban đầu, vẫn so descriptor đã mở với đường dẫn hiện tại
        // khi filesystem cung cấp identity; không coi đây là bảo đảm nguyên tử.
        let currentIdentity = identity(source)
        if let currentIdentity = currentIdentity, currentIdentity != openedIdentity { throw CopyFailure.changed }
        if originalIdentity != nil, currentIdentity == nil { throw CopyFailure.changed }
        if let originalSize = values.fileSize {
            guard after.fileSize == originalSize, Int64(originalSize) == total else { throw CopyFailure.changed }
        }
        if let originalDate = values.contentModificationDate, after.contentModificationDate != originalDate { throw CopyFailure.changed }
        guard total > 0 else { throw CopyFailure.empty }
    }

    // Các đuôi được quét; AVFoundation có thể không phát được mọi codec bên trong.

    static func scanFolder(_ folder: URL, maximumFiles: Int = 1_000, maximumEntries: Int = 50_000, maximumDepth: Int = 20, cancellation: ImportCancellation? = nil, collectSidecars: Bool = false) -> AudioFolderScan {
        let manager = FileManager.default
        var inaccessible = 0
        guard maximumFiles > 0, maximumEntries > 0, maximumDepth > 0,
              let enumerator = manager.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey],
                                                  options: [.skipsHiddenFiles], errorHandler: { _, _ in inaccessible += 1; return true }) else {
            return AudioFolderScan(files: [], sidecars: [], sidecarsTruncated: false, truncated: false, inaccessible: 1, cancelled: cancellation?.isCancelled ?? false)
        }
        var files: [URL] = []
        var sidecars: [URL] = []
        var sidecarsTruncated = false
        var visited = 0
        var truncated = false
        for case let url as URL in enumerator {
            if cancellation?.isCancelled == true { break }
            visited += 1
            if visited > maximumEntries { truncated = true; break }
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey]) else {
                inaccessible += 1
                enumerator.skipDescendants()
                continue
            }
            if values.isSymbolicLink == true { enumerator.skipDescendants(); continue }
            if enumerator.level > maximumDepth {
                if values.isDirectory == true { enumerator.skipDescendants() }
                truncated = true
                continue
            }
            guard values.isRegularFile == true else { continue }
            if collectSidecars && ["lrc", "txt"].contains(url.pathExtension.lowercased()) {
                if sidecars.count < maximumFiles { sidecars.append(url) } else { sidecarsTruncated = true }
                continue
            }
            guard OpenAudioPolicy.supportedExtensions.contains(url.pathExtension.lowercased()) else { continue }
            if files.count >= maximumFiles { truncated = true; break }
            files.append(url)
        }
        return AudioFolderScan(files: files, sidecars: sidecars, sidecarsTruncated: sidecarsTruncated, truncated: truncated, inaccessible: inaccessible, cancelled: cancellation?.isCancelled ?? false)
    }

    static func copyFiles(_ urls: [URL], destination: URL, renameDuplicates: Bool,
                          cancellation: ImportCancellation? = nil, progress: (Int, Int) -> Void = { _, _ in }) -> AudioImportReport {
        var report = AudioImportReport()
        let manager = FileManager.default
        let selected = Array(urls.prefix(maximumSelectedFiles))
        if urls.count > selected.count {
            report.scanWarning = "Chỉ xử lý \(maximumSelectedFiles) tệp đầu tiên; còn \(urls.count - selected.count) tệp chưa được nhập."
        }
        for (index, source) in selected.enumerated() {
            if cancellation?.isCancelled == true { report.cancelled = true; break }
            defer {
                let completed = index + 1
                if completed == 1 || completed == selected.count || completed % 25 == 0 { progress(completed, selected.count) }
            }
            guard OpenAudioPolicy.accepts(source) else {
                report.unsupported += 1
                continue
            }
            let permitted = source.startAccessingSecurityScopedResource()
            defer { if permitted { source.stopAccessingSecurityScopedResource() } }
            guard let filename = ImportNamePolicy.choose(source.lastPathComponent, renameDuplicates: renameDuplicates,
                exists: { manager.fileExists(atPath: destination.appendingPathComponent($0).path) }) else {
                report.skipped += 1; continue
            }
            let target = destination.appendingPathComponent(filename)
            let temporary = destination.appendingPathComponent(".import-" + UUID().uuidString)
            var coordinateError: NSError?
            var copyError: Error?
            var didCoordinate = false
            var createdTemporary = false
            let coordinator = NSFileCoordinator(filePresenter: nil)
            coordinator.coordinate(readingItemAt: source, options: [], error: &coordinateError) { readableURL in
                didCoordinate = true
                do {
                    try copyBounded(from: readableURL, to: temporary, cancellation: cancellation, onCreated: { createdTemporary = true })
                    if cancellation?.isCancelled == true { throw CopyFailure.cancelled }
                    try manager.moveItem(at: temporary, to: target)
                    report.imported += 1
                    report.copiedFiles.append((source: source, filename: filename))
                    if filename != source.lastPathComponent { report.renamed += 1 }
                } catch {
                    copyError = error
                    if createdTemporary { try? manager.removeItem(at: temporary) }
                }
            }
            if let error = copyError as? CopyFailure, case .cancelled = error {
                report.cancelled = true
                break
            }
            let failure: String?
            if let error = coordinateError ?? (copyError as NSError?) {
                failure = error.localizedDescription
            } else if !didCoordinate {
                failure = "Không thể truy cập tệp thông qua nhà cung cấp."
            } else { failure = nil }
            if let failure = failure {
                report.failureCount += 1
                if report.failures.count < maximumDisplayedFailures {
                    report.failures.append("\(source.lastPathComponent): \(failure)")
                }
            }
        }
        if cancellation?.isCancelled == true { report.cancelled = true }
        return report
    }
}
