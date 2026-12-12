import Foundation

struct LyricWord {
    let time: Double
    let text: String
}

struct LyricLine: Identifiable {
    let id: Int
    let time: Double
    let text: String
    var words: [LyricWord] = []
}

enum LRCParser {
    static let maximumBytes = 1_000_000
    static let maximumLineBytes = 4_000
    static let maximumLines = 10_000
    /// Trả ID của mốc cuối không muộn hơn vị trí; giả định danh sách đã sắp xếp.
    static func activeLineID(_ lines: [LyricLine], position: Double) -> Int? {
        guard position.isFinite else { return nil }
        var low = 0, high = lines.count
        while low < high {
            let middle = low + (high - low) / 2
            if lines[middle].time <= position { low = middle + 1 } else { high = middle }
        }
        return low > 0 ? lines[low - 1].id : nil
    }

    /// Mốc gần nhất thực sự trước/sau thời gian hiện tại, không lặp lại các mốc trùng.
    static func adjacentTime(_ lines: [LyricLine], position: Double, forward: Bool) -> Double? {
        guard position.isFinite else { return nil }
        var low = 0, high = lines.count
        while low < high {
            let middle = low + (high - low) / 2
            let isBeforeBoundary = forward ? lines[middle].time <= position : lines[middle].time < position
            if isBeforeBoundary { low = middle + 1 } else { high = middle }
        }
        if forward { return low < lines.count ? lines[low].time : nil }
        return low > 0 ? lines[low - 1].time : nil
    }

    /// Enhanced LRC: thẻ <mm:ss.xx> đánh dấu thời điểm bắt đầu đoạn chữ theo sau.
    /// Nếu thẻ sai thứ tự hoặc vượt giới hạn, giữ nguyên nội dung thay vì đoán.
    static func enhancedWords(_ lyric: String, lineTime: Double, offset: Double) -> [LyricWord]? {
        guard lyric.contains("<"), lyric.utf8.count <= maximumLineBytes, lineTime.isFinite, offset.isFinite,
              let regex = try? NSRegularExpression(pattern: #"<(\d{1,3}):(\d{1,2})(?:[\.:](\d{1,3}))?>"#) else { return nil }
        let ns = lyric as NSString
        let matches = regex.matches(in: lyric, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty, matches.count <= 256 else { return nil }
        var words: [LyricWord] = []
        if matches[0].range.location > 0 {
            words.append(LyricWord(time: lineTime, text: ns.substring(to: matches[0].range.location)))
        }
        var lastTime = lineTime
        for (index, match) in matches.enumerated() {
            guard let minute = Double(ns.substring(with: match.range(at: 1))),
                  let second = Double(ns.substring(with: match.range(at: 2))), second < 60 else { return nil }
            let range = match.range(at: 3)
            let digits = range.location == NSNotFound ? "" : ns.substring(with: range)
            let fraction = digits.isEmpty ? 0 : (Double(digits) ?? 0) / pow(10.0, Double(digits.count))
            let time = max(0, minute * 60 + second + fraction - offset)
            guard time >= lastTime else { return nil }
            lastTime = time
            let start = NSMaxRange(match.range)
            let end = index + 1 < matches.count ? matches[index + 1].range.location : ns.length
            guard end >= start else { return nil }
            let text = ns.substring(with: NSRange(location: start, length: end - start))
            if !text.isEmpty { words.append(LyricWord(time: time, text: text)) }
        }
        return words.isEmpty ? nil : words
    }

    /// Đọc các mốc liên tiếp ở đầu dòng; mốc trong nội dung lời được giữ nguyên.
    static func parse(_ input: String) -> [LyricLine] {
        guard input.utf8.count <= maximumBytes,
              let regex = try? NSRegularExpression(pattern: #"[ \t]*\[(\d{1,3}):(\d{1,2})(?:[\.:](\d{1,3}))?\]"#),
              let offsetRegex = try? NSRegularExpression(pattern: #"(?i)^[ \t]*\[offset:([+-]?\d+)\][ \t]*$"#) else { return [] }
        let text = input.hasPrefix("\u{FEFF}") ? String(input.dropFirst()) : input
        let rawLines = text.components(separatedBy: .newlines)
        guard rawLines.count <= maximumLines,
              rawLines.allSatisfy({ $0.utf8.count <= maximumLineBytes }) else { return [] }
        var offset = 0.0
        for raw in rawLines {
            let ns = raw as NSString
            if let match = offsetRegex.firstMatch(in: raw, range: NSRange(location: 0, length: ns.length)),
               let milliseconds = Double(ns.substring(with: match.range(at: 1))), milliseconds.isFinite {
                offset = milliseconds / 1000
                break
            }
        }
        var result: [(time: Double, text: String, words: [LyricWord], order: Int)] = []
        for raw in rawLines {
            let ns = raw as NSString
            var cursor = 0
            var matches: [NSTextCheckingResult] = []
            while cursor < ns.length,
                  let match = regex.firstMatch(in: raw, options: [.anchored], range: NSRange(location: cursor, length: ns.length - cursor)) {
                matches.append(match)
                guard matches.count <= maximumLines - result.count else { return [] }
                cursor = match.range.location + match.range.length
            }
            guard !matches.isEmpty else { continue }
            let lyric = ns.substring(from: cursor).trimmingCharacters(in: .whitespaces)
            guard !lyric.isEmpty else { continue }
            for match in matches {
                let minute = Double(ns.substring(with: match.range(at: 1))) ?? 0
                let seconds = Double(ns.substring(with: match.range(at: 2))) ?? 0
                guard seconds < 60 else { continue }
                let fractionRange = match.range(at: 3)
                var fraction = 0.0
                if fractionRange.location != NSNotFound {
                    let digits = ns.substring(with: fractionRange)
                    fraction = (Double(digits) ?? 0) / pow(10.0, Double(digits.count))
                }
                guard result.count < maximumLines else { return [] }
                // Offset LRC dương khiến lời xuất hiện sớm hơn.
                let lineTime = max(0, minute * 60 + seconds + fraction - offset)
                // Các dòng lặp mốc không xác định rõ cách dịch mốc từng từ; giữ nguyên thay vì tự suy đoán.
                let words = matches.count == 1 ? enhancedWords(lyric, lineTime: lineTime, offset: offset) : nil
                let display = words.map { $0.map(\.text).joined() } ?? lyric
                result.append((lineTime, display, words ?? [], result.count))
            }
        }
        result.sort { $0.time == $1.time ? $0.order < $1.order : $0.time < $1.time }
        return result.enumerated().map { LyricLine(id: $0.offset, time: $0.element.time, text: $0.element.text, words: $0.element.words) }
    }
}
