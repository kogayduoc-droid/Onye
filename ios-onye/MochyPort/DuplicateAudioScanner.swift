import Foundation
import CryptoKit

struct DuplicateAudioFile {
    let id: String
    let url: URL
}
struct DuplicateAudioGroup: Identifiable {
    let id: String
    let filenames: [String]
    let size: Int64
}
struct DuplicateAudioReport {
    let groups: [DuplicateAudioGroup]
    let checked: Int
    let hashed: Int
    let unreadable: Int
    let sizeLimitSkipped: Int
    let unprocessed: Int
    let cancelled: Bool
}

enum DuplicateAudioScanner {
    static let maximumFiles = 1_000
    static let maximumFileBytes: Int64 = 500_000_000
    static let maximumTotalBytes: Int64 = 2_000_000_000
    private struct Candidate { let file: DuplicateAudioFile; let size: Int64; let modified: Date }

    static func scan(_ input: [DuplicateAudioFile], cancellation: ImportCancellation,
                     fileLimit: Int = maximumFiles, totalLimit: Int64 = maximumTotalBytes,
                     perFileLimit: Int64 = maximumFileBytes, progress: (Int, Int) -> Void = { _, _ in }) -> DuplicateAudioReport {
        let files = Array(input.prefix(max(0, min(fileLimit, maximumFiles))))
        let budget = max(0, totalLimit)
        var candidates: [Candidate] = [], unreadable = 0, sizeLimitSkipped = 0
        var processed = 0, hashed = 0, spent: Int64 = 0, unprocessed = input.count - files.count
        for file in files {
            if cancellation.isCancelled { break }
            processed += 1
            guard file.url.isFileURL, !file.id.isEmpty,
                  let values = try? URL(fileURLWithPath: file.url.path).resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]),
                  values.isRegularFile == true, values.isSymbolicLink != true,
                  let size = values.fileSize, size > 0, let modified = values.contentModificationDate else { unreadable += 1; continue }
            guard Int64(size) <= perFileLimit else { sizeLimitSkipped += 1; continue }
            candidates.append(Candidate(file: file, size: Int64(size), modified: modified))
        }
        unprocessed += files.count - processed
        let sizes = Dictionary(grouping: candidates, by: \.size)
        let potential = candidates.filter { (sizes[$0.size]?.count ?? 0) > 1 }
        var groups: [String: (size: Int64, names: [String])] = [:]
        var attempted = 0
        for candidate in potential {
            if cancellation.isCancelled { unprocessed += potential.count - attempted; break }
            attempted += 1
            guard candidate.size <= budget - spent else { unprocessed += 1; continue }
            // Reserving the full size keeps even failed/changed files within the I/O budget.
            spent += candidate.size
            do {
                let handle = try FileHandle(forReadingFrom: candidate.file.url)
                defer { try? handle.close() }
                var hash = SHA256(), bytes: Int64 = 0
                while true {
                    if cancellation.isCancelled { throw CancellationError() }
                    guard let data = try handle.read(upToCount: 1_048_576), !data.isEmpty else { break }
                    guard Int64(data.count) <= candidate.size - bytes else { throw CocoaError(.fileReadCorruptFile) }
                    bytes += Int64(data.count)
                    hash.update(data: data)
                }
                let after = try URL(fileURLWithPath: candidate.file.url.path).resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey])
                guard bytes == candidate.size, after.isRegularFile == true, after.isSymbolicLink != true,
                      after.fileSize.map { Int64($0) } == candidate.size, after.contentModificationDate == candidate.modified else {
                    unreadable += 1; continue
                }
                let digest = hash.finalize().map { String(format: "%02x", $0) }.joined()
                let key = "\(candidate.size):\(digest)"
                if groups[key] == nil { groups[key] = (candidate.size, []) }
                groups[key]?.names.append(candidate.file.id)
                hashed += 1
            } catch is CancellationError {
                unprocessed += 1 + potential.count - attempted
                break
            } catch { unreadable += 1 }
            if attempted == 1 || attempted % 10 == 0 || attempted == potential.count { progress(attempted, potential.count) }
        }
        let duplicates = groups.compactMap { key, value -> DuplicateAudioGroup? in
            guard value.names.count > 1 else { return nil }
            return DuplicateAudioGroup(id: key, filenames: value.names.sorted(), size: value.size)
        }.sorted { ($0.filenames.first ?? "") < ($1.filenames.first ?? "") }
        return DuplicateAudioReport(groups: duplicates, checked: processed, hashed: hashed, unreadable: unreadable,
                                    sizeLimitSkipped: sizeLimitSkipped, unprocessed: unprocessed, cancelled: cancellation.isCancelled)
    }
}
