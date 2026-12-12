import Foundation

enum FolderLyricsImport {
    static let maximumTotalBytes = 10_000_000

    /// Chỉ ghép một-một: cùng thư mục và tên gốc chính xác; tên trùng gây mơ hồ bị bỏ qua.
    static func pairs(audio: [URL], lyrics: [URL], copied: [(source: URL, filename: String)]) -> [(URL, String)] {
        func key(_ url: URL) -> String { url.standardizedFileURL.deletingPathExtension().path }
        let audioGroups = Dictionary(grouping: audio, by: key)
        let lyricGroups = Dictionary(grouping: lyrics, by: key)
        return copied.compactMap { copy in
            let id = key(copy.source)
            guard audioGroups[id]?.count == 1, let matches = lyricGroups[id], matches.count == 1 else { return nil }
            return (matches[0], copy.filename)
        }
    }

    static func ambiguousCount(audio: [URL], lyrics: [URL], copied: [(source: URL, filename: String)]) -> Int {
        func key(_ url: URL) -> String { url.standardizedFileURL.deletingPathExtension().path }
        let audioGroups = Dictionary(grouping: audio, by: key)
        let lyricGroups = Dictionary(grouping: lyrics, by: key)
        return copied.reduce(0) { count, item in
            let id = key(item.source)
            guard let matches = lyricGroups[id], !matches.isEmpty else { return count }
            return count + ((audioGroups[id]?.count != 1 || matches.count != 1) ? 1 : 0)
        }
    }

    static func collect(scan: AudioFolderScan, report: inout AudioImportReport, cancellation: ImportCancellation?) {
        // Nếu quét không hoàn chỉnh, không thể chứng minh ánh xạ là duy nhất.
        guard !scan.cancelled, !scan.truncated, !scan.sidecarsTruncated, scan.inaccessible == 0 else {
            report.sidecarWarning = "Không ghép lời vì quét thư mục chưa đầy đủ."
            return
        }
        report.sidecarAmbiguous = ambiguousCount(audio: scan.files, lyrics: scan.sidecars, copied: report.copiedFiles)
        var total = 0
        for (url, filename) in pairs(audio: scan.files, lyrics: scan.sidecars, copied: report.copiedFiles) {
            if cancellation?.isCancelled == true { report.cancelled = true; break }
            do {
                let lyrics = try LyricsImport.read(url)
                let bytes = lyrics.storedText.utf8.count
                guard total <= maximumTotalBytes - bytes else {
                    report.sidecarWarning = "Đã đạt tổng giới hạn 10 MB lời mỗi lần nhập."
                    break
                }
                total += bytes
                report.sidecarLyrics[filename] = lyrics.storedText
            } catch { report.sidecarFailures += 1 }
        }
    }
}
