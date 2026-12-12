import Foundation

struct SubsonicLyricsEnvelope: Decodable {
    let response: Response
    enum CodingKeys: String, CodingKey { case response = "subsonic-response" }
    struct Response: Decodable { let status: String; let lyricsList: List? }
    struct List: Decodable { let structuredLyrics: [Entry]? }
    struct Line: Decodable { let start: Int64?; let value: String }
    struct Cue: Decodable { let start: Int64?; let value: String? }
    struct CueLine: Decodable { let index: Int; let value: String; let cue: [Cue]? }
    struct Entry: Decodable {
        let lang: String
        let kind: String?
        let cueLine: [CueLine]?
        let synced: Bool
        let offset: Int64?
        let displayArtist: String?
        let displayTitle: String?
        let line: [Line]

        var label: String {
            let language = lang == "und" || lang == "xxx" || lang.isEmpty ? "Không rõ ngôn ngữ" : String(lang.prefix(60))
            let layer = kind.flatMap { $0.isEmpty ? nil : String($0.prefix(40)) }.map { " · " + $0 } ?? ""
            return language + layer + (synced ? " · đồng bộ" : " · lời thường")
        }

        /// Chỉ chuyển cue nếu các đoạn ghép chính xác thành dòng gốc và mốc tăng dần.
        private func enhancedText(_ item: Line, source: CueLine?, lineMilliseconds: Int64, adjustment: Int64) -> String? {
            guard let source = source,
                  source.value == item.value.trimmingCharacters(in: .whitespaces),
                  let cues = source.cue, !cues.isEmpty, cues.count <= 256,
                  cues.compactMap(\.value).joined() == source.value,
                  !source.value.contains("<"), !source.value.contains("
"), !source.value.contains("
") else { return nil }
            var result = ""
            var previous = lineMilliseconds
            for cue in cues {
                guard let start = cue.start, let value = cue.value, (0...60_000_000).contains(start) else { return nil }
                let time = max(0, start - adjustment)
                guard time >= previous, time <= 59_999_999 else { return nil }
                previous = time
                result += String(format: "<%02lld:%02lld.%03lld>", time / 60_000, (time / 1_000) % 60, time % 1_000) + value
                guard result.utf8.count <= LRCParser.maximumLineBytes - 20 else { return nil }
            }
            return result
        }

        func prepare() -> ImportedLyrics? {
            guard !line.isEmpty, line.count <= LRCParser.maximumLines,
                  line.allSatisfy({ $0.value.utf8.count <= LRCParser.maximumLineBytes && !$0.value.contains("\n") && !$0.value.contains("\r") }) else { return nil }
            if !synced {
                return try? LyricsImport.prepare(Data(line.map(\.value).joined(separator: "\n").utf8), fileExtension: "txt")
            }
            // OpenSubsonic: offset dương hiển thị sớm hơn.
            let adjustment = offset ?? 0
            guard (-86_400_000...86_400_000).contains(adjustment) else { return nil }
            var encoded: [String] = []
            var cueByIndex: [Int: CueLine] = [:]
            var duplicates = Set<Int>()
            if let candidates = cueLine, candidates.count <= LRCParser.maximumLines {
                for candidate in candidates where candidate.index >= 0 && candidate.index < line.count {
                    if cueByIndex[candidate.index] != nil { duplicates.insert(candidate.index) }
                    else { cueByIndex[candidate.index] = candidate }
                }
                for index in duplicates { cueByIndex.removeValue(forKey: index) }
            }
            for (index, item) in line.enumerated() {
                guard let start = item.start, (0...60_000_000).contains(start) else { return nil }
                let ms = max(0, start - adjustment)
                guard ms <= 59_999_999 else { return nil }
                let text = item.value.trimmingCharacters(in: .whitespaces)
                guard !text.isEmpty else { continue }
                let enhanced = enhancedText(item, source: cueByIndex[index], lineMilliseconds: ms, adjustment: adjustment)
                // Tránh hiểu nhầm văn bản server bắt đầu bằng mốc LRC là thẻ thứ hai.
                let content = enhanced ?? text
                let safeText = content.hasPrefix("[") ? "\u{200B}" + content : content
                encoded.append(String(format: "[%02lld:%02lld.%03lld]", ms / 60_000, (ms / 1_000) % 60, ms % 1_000) + safeText)
            }
            return try? LyricsImport.prepare(Data(encoded.joined(separator: "\n").utf8), fileExtension: "lrc")
        }
    }
}
